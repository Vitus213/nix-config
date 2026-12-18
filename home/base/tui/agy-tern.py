"""Remember foreground Antigravity conversations and resume only in a new Tern shell."""

import argparse
import base64
import fcntl
import hashlib
import json
import os
import re
import sqlite3
import subprocess
import sys
import tempfile
import time
from pathlib import Path
from urllib.parse import unquote

import psutil

CLI = Path.home() / ".gemini/antigravity-cli"
STATE = CLI.parent / "tern-resume"
ID = re.compile(r"[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}")
PERMISSION = "--dangerously-skip-permissions"

# Only restore supported interactive flags. Never save prompts or arbitrary argv.
options = argparse.ArgumentParser(
    add_help=False, allow_abbrev=False, exit_on_error=False
)
options.add_argument("--conversation", "--resume", "-r")
options.add_argument("--continue", "-c", action="store_true")
options.add_argument("--prompt-interactive", "-i")
options.add_argument(PERMISSION, nargs="?", const="true", default="false")
options.add_argument("--sandbox", action="store_true")
for flag in ("model", "mode", "effort"):
    options.add_argument("--" + flag)


def launch(program, *argv):
    # Tern otherwise queues the original agy command at the first prompt,
    # which could reopen an old conversation after the restored CLI exits.
    try:
        _, other = options.parse_known_args(argv)
    except argparse.ArgumentError:
        other = True
    if not other and os.environ.get("OSC7577_TOKEN"):
        helper = Path.home() / ".local/libexec/agy-tern-resume"
        encoded = base64.b64encode(os.fsencode(helper)).decode()
        body = f"pid={os.getpid()}:time={int(time.time())}:argv={encoded}"
        digest = hashlib.sha256(
            body.encode() + b":" + os.environb[b"OSC7577_TOKEN"]
        ).hexdigest()
        print(f"\033]7577;{body}:mac={digest}\007", end="", flush=True)
    os.execv(program, [program, *argv])


def identity(process):
    return [process.pid, process.create_time()]


def session(process, socket):
    env = process.environ()
    pane = env.get("TERN_PANE", "")
    if not pane.isdecimal() or env.get("TERN_PANE_SOCKET") != socket:
        return None
    parent = process.parent()
    if not parent:
        return None
    astra = parent.name() == "bun" and any(
        arg.endswith("-agy-astra.js") for arg in parent.cmdline()[1:4]
    )
    shell = parent.parent() if astra else parent
    daemon = shell and shell.parent()
    if (
        not daemon
        or daemon.name() != "tern"
        or shell.name() != "bash"
        or bool(env.get("AGY_LLM_GATEWAY_URL")) != astra
        or shell.terminal() != process.terminal()
        or shell.cwd() != process.cwd()
    ):
        return None
    args, other = options.parse_known_args(process.cmdline()[1:])
    if other:
        return None
    # /resume and /fork change the lock, not the original command line.
    locks = [
        path.stem
        for file in process.open_files()
        if (path := Path(file.path)).parent == CLI / "presence"
        and path.suffix == ".lock"
        and ID.fullmatch(path.stem)
    ]
    if len(locks) != 1 or not (CLI / "conversations" / f"{locks[0]}.db").is_file():
        return None
    return STATE / f"{pane}.json", {
        "socket": socket,
        "shell": identity(shell),
        "daemon": identity(daemon),
        "cwd": process.cwd(),
        "conversation": locks[0],
        "astra": astra,
        "approve": args.dangerously_skip_permissions == "true",
        "sandbox": args.sandbox,
        "model": args.model,
        "mode": args.mode,
        "effort": args.effort,
    }


def foreground(ps, socket):
    # One process table per scan. Only inspect our foreground agy processes.
    rows = subprocess.check_output(
        [ps, "-U", str(os.getuid()), "-o", "pid=,pgid=,tpgid=,comm="],
        encoding="utf-8",
        errors="replace",
    )
    for line in rows.splitlines():
        if not line.endswith("agy"):
            continue
        pid, group, front, command = line.split(None, 3)
        if group != front or Path(command).name != "agy":
            continue
        try:
            if item := session(psutil.Process(int(pid)), socket):
                yield item
        except (psutil.NoSuchProcess, psutil.AccessDenied, argparse.ArgumentError):
            continue


def watch(ps, socket):
    STATE.mkdir(mode=0o700, parents=True, exist_ok=True)
    known = {}
    for path in STATE.glob("*.json"):
        try:
            data = json.loads(path.read_text())
            if (
                data["socket"] == socket
                and isinstance(data["shell"], list)
                and len(data["shell"]) == 2
            ):
                known[path] = data
        except (FileNotFoundError, ValueError, KeyError, TypeError):
            continue
    while True:
        current = dict(foreground(ps, socket))
        for path, data in current.items():
            if known.get(path) == data:
                continue
            with tempfile.NamedTemporaryFile(dir=STATE, mode="w", delete=False) as tmp:
                json.dump(data, tmp)
            os.replace(tmp.name, path)
            known[path] = data
        for path in known.keys() - current.keys():
            data = known[path]
            # A surviving shell means the user left agy. A lost daemon must
            # leave the last snapshot for the new login shell, even at shutdown.
            del known[path]
            try:
                if identity(psutil.Process(data["shell"][0])) == data["shell"]:
                    path.unlink(missing_ok=True)
            except psutil.NoSuchProcess:
                pass
        time.sleep(2)


def available(conversation):
    if (
        not ID.fullmatch(conversation)
        or not (CLI / "conversations" / f"{conversation}.db").is_file()
    ):
        return False
    try:
        with (CLI / "presence" / f"{conversation}.lock").open("rb") as lock:
            # A rapidly restarted daemon can beat the old CLI's SIGHUP cleanup.
            deadline = time.monotonic() + 2
            while True:
                try:
                    fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
                    break
                except BlockingIOError:
                    if time.monotonic() >= deadline:
                        return False
                    time.sleep(0.1)
    except FileNotFoundError:
        pass
    db = (CLI / "conversation_summaries.db").as_uri() + "?mode=ro"
    with sqlite3.connect(db, uri=True, timeout=1) as conn:
        row = conn.execute(
            "SELECT workspace_uris FROM conversation_summaries WHERE conversation_id = ?",
            (conversation,),
        ).fetchone()
    return row and any(
        uri.startswith("file:///") and Path(unquote(uri[7:])).resolve() == Path.cwd()
        for uri in json.loads(row[0])
    )


def claim(source):
    pane = os.environ["TERN_PANE"]
    path = STATE / f"{pane}.json"
    if not pane.isdecimal() or not path.is_file():
        return None
    shell = psutil.Process(os.getppid())
    daemon = shell.parent()
    if shell.name() != "bash" or not daemon or daemon.name() != "tern":
        return None
    data = json.loads(path.read_text())
    if data["socket"] != os.environ["TERN_PANE_SOCKET"] or data["daemon"] == identity(
        daemon
    ):
        return None
    if source != "native":
        env = shell.environ()
        # Tern owns native registrations, including OMP. With no registration,
        # newer Tern replays plain agy at the prompt, but not the Bun launcher.
        if env.get("TERN_RESUME_FILE"):
            return None
        replay = bool(env.get("OSC7577_TOKEN")) and not data["astra"]
        if replay != (source == "launch"):
            return None
    # Consume even rejected replays so they cannot reopen the original command.
    path.unlink()
    if os.getcwd() != data["cwd"] or not available(data["conversation"]):
        sys.exit(0)
    return data


def resume_args(data):
    argv = [
        "--conversation",
        data["conversation"],
        PERMISSION if data["approve"] else PERMISSION + "=false",
    ]
    if data["sandbox"]:
        argv.append("--sandbox")
    for flag in ("model", "mode", "effort"):
        if data[flag]:
            argv.append(f"--{flag}={data[flag]}")
    return argv


if __name__ == "__main__":
    source = sys.argv[1]
    if source == "watch":
        watch(*sys.argv[2:])
    else:
        try:
            saved = claim(source)
            if source == "launch":
                launch(sys.argv[2], *(resume_args(saved) if saved else sys.argv[3:]))
            elif saved:
                agy, astra = sys.argv[2:]
                if saved["astra"]:
                    os.environ["AGY_TERN_RESTORE"] = "1"
                program = astra if saved["astra"] else agy
                os.execv(program, [program, *resume_args(saved)])
        except (
            OSError,
            ValueError,
            KeyError,
            TypeError,
            sqlite3.Error,
            psutil.Error,
        ) as error:
            print(
                f"AGY 自动恢复失败（{type(error).__name__}），可用 /resume 选择对话。",
                file=sys.stderr,
            )
            sys.exit(1)
