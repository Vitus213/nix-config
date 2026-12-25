#!/usr/bin/env python3
"""把 omp 会话新增轮次里的最终结论蒸馏进 Hindsight，替代实时自动写入。

`hindsight.autoRetain` 关闭后，本脚本是夜间批量的写入通道。它不读会话内容：先找出上次
运行后新增了轮次的会话，再为每个会话在其原目录启动一个无头 omp 会话（`omp -p`），
由提示词完成阅读、去重和 `retain`，并 yield 实际读到的轮数与写入的条目。

状态文件记录每个会话已处理的轮数（高水位），每成功一个会话就落盘一次。失败的会话下次
重试，同一起点连续失败 3 次后跳过这段轮次，避免每晚重复消耗。跨天继续的会话只处理新增轮次。
"""

from __future__ import annotations

import argparse
import json
import os
import shutil
import subprocess
import sys
import time
from dataclasses import dataclass
from datetime import datetime
from pathlib import Path

STATE_VERSION = 1
FAILURES_BEFORE_SKIP = 3
MESSAGE_MARK = b'{"type":"message"'
USER_MARK = b'"role":"user"'
SESSION_MARK = b'{"type":"session"'
TITLE_MARK = b'{"type":"title"'
OMP_FLAGS = [
    "-p",
    "--no-session",
    "--no-title",
    "--no-lsp",
    "--no-extensions",
    "--no-skills",
    "--no-rules",
    "--no-context-files",
    # 蒸馏只需要 read / recall / retain，不加载任何 MCP server。
    "--only-mcp",
    "omp-memory-distill-no-mcp",
    "--tools",
    "read,retain,recall",
]


def log(message: str) -> None:
    print(f"omp-memory-distill: {message}", flush=True)


@dataclass
class Session:
    id: str
    cwd: str
    title: str
    started: str
    turns: int
    mtime: float

    @property
    def label(self) -> str:
        return self.title or self.id


def scan_sessions(root: Path) -> list[Session]:
    """读取 `root/<cwd>/<时间>_<id>.jsonl`：会话头给出 cwd、标题和起始日期，用户消息数即轮数。"""
    sessions = []
    for path in sorted(root.glob("*/*.jsonl")):
        header = None
        title = ""
        turns = 0
        try:
            with path.open("rb") as fh:
                for line in fh:
                    if line.startswith(MESSAGE_MARK):
                        if USER_MARK in line:
                            turns += 1
                    elif line.startswith(SESSION_MARK):
                        header = json.loads(line)
                    elif line.startswith(TITLE_MARK):
                        title = str(json.loads(line).get("title") or "")
        except (OSError, ValueError) as exc:
            log(f"无法读取会话文件 {path.name}，已跳过：{exc}")
            continue
        # 没有用户消息的会话（启动后即退出）没有可蒸馏的内容，也不必进入状态文件。
        if header is None or header.get("id") is None or header.get("cwd") is None or turns == 0:
            continue
        sessions.append(
            Session(
                id=str(header["id"]),
                cwd=str(header["cwd"]),
                title=title or str(header.get("title") or ""),
                started=str(header.get("timestamp") or "")[:10],
                turns=turns,
                mtime=path.stat().st_mtime,
            )
        )
    return sessions


def load_state(path: Path) -> dict | None:
    try:
        with path.open(encoding="utf-8") as fh:
            state = json.load(fh)
    except FileNotFoundError:
        return None
    if state.get("version") != STATE_VERSION:
        raise SystemExit(f"omp-memory-distill: 无法识别的状态文件 {path}（version={state.get('version')}）")
    return state


def save_state(path: Path, state: dict) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    tmp = path.with_name(path.name + ".tmp")
    with tmp.open("w", encoding="utf-8") as fh:
        json.dump(state, fh, ensure_ascii=False, indent=1, sort_keys=True)
        fh.write("\n")
    os.chmod(tmp, 0o600)
    os.replace(tmp, path)


def initial_state(sessions: list[Session], init_since: float) -> dict:
    """首次运行没有高水位：`init_since` 之后仍在活动的会话从头蒸馏，其余视为已被旧的自动写入覆盖。"""
    return {
        "version": STATE_VERSION,
        "sessions": {s.id: {"cwd": s.cwd, "turns": s.turns if s.mtime <= init_since else 0} for s in sessions},
    }


def pending(sessions: list[Session], state: dict, min_turns: int, grace: float, now: float) -> list[Session]:
    """有足够新增轮次、且已静置 `grace` 秒的会话，最近活动的排在前面。"""
    todo = [
        s
        for s in sessions
        if s.turns - state["sessions"].get(s.id, {}).get("turns", 0) >= min_turns and now - s.mtime > grace
    ]
    return sorted(todo, key=lambda s: s.mtime, reverse=True)


def prune(state: dict, sessions: list[Session]) -> None:
    alive = {s.id for s in sessions}
    for sid in [sid for sid in state["sessions"] if sid not in alive]:
        del state["sessions"][sid]


def build_prompt(template: str, session: Session, first: int, last: int, written: list[str]) -> str:
    listing = (
        f"- `{session.id}`｜{session.title or '无标题'}｜第 {first}–{last} 轮"
        f"（会话共 {session.turns} 轮）｜{session.started}"
    )
    dedupe = "\n".join(f"- {item}" for item in written) or "（无）"
    return template.replace("{cwd}", session.cwd).replace("{session}", listing).replace("{written}", dedupe)


def parse_duration(value: str) -> int:
    """与 omp `--max-time` 的写法一致：纯数字为秒，也接受 `90s`、`20m`、`1h`。"""
    units = {"s": 1, "m": 60, "h": 3600}
    try:
        return int(value[:-1]) * units[value[-1].lower()] if value[-1].isalpha() else int(value)
    except (KeyError, ValueError):
        raise SystemExit(f"omp-memory-distill: 无法识别的时长 {value}") from None


def parse_since(value: str) -> float:
    """接受 epoch 秒或 ISO 8601 时间；不带时区的按本地时间。"""
    try:
        return float(value)
    except ValueError:
        pass
    parsed = datetime.fromisoformat(value)
    if parsed.tzinfo is None:
        parsed = parsed.astimezone()
    return parsed.timestamp()


def tail(text: str, lines: int = 8) -> str:
    """stderr 的末尾几行；去掉 print 模式的进度提示，只留下警告和错误。"""
    kept = [line for line in text.splitlines() if line.strip() and line.strip() != "Working..."]
    return "\n".join(line[:400] for line in kept[-lines:])


def find_omp() -> str | None:
    """launchd 的 PATH 很短，找不到时按各平台已知的安装位置兜底。"""
    found = shutil.which("omp")
    if found:
        return found
    for fallback in (
        Path.home() / ".local/bin/omp",
        Path.home() / ".cache/.bun/bin/omp",
        Path("/opt/homebrew/bin/omp"),
        Path("/usr/local/bin/omp"),
    ):
        if os.access(fallback, os.X_OK):
            return str(fallback)
    return None


def hindsight_enabled(omp: str) -> bool:
    """通过 omp 读取生效配置；后端不是 hindsight 时没有可写的记忆库，也说明本机不需要蒸馏。"""
    try:
        proc = subprocess.run([omp, "read", "cfg://memory"], capture_output=True, text=True, timeout=60)
    except (OSError, subprocess.TimeoutExpired):
        return False
    first = proc.stdout.splitlines()[0] if proc.stdout else ""
    return proc.returncode == 0 and first.startswith("backend:") and '"hindsight"' in first


def distil(
    omp: str,
    args: argparse.Namespace,
    session: Session,
    first: int,
    last: int,
    written: list[str],
    template: str,
) -> object | None:
    """为单个会话跑一次无头 omp；成功返回 yield 的结果，失败返回 None。"""
    cmd = [
        omp,
        *OMP_FLAGS,
        "--cwd",
        session.cwd,
        "--model",
        args.model,
        "--output-schema",
        str(args.schema),
        "--max-time",
        args.max_time,
        "--max-cost",
        str(args.max_cost),
    ]
    if Path(session.cwd) == Path.home():
        cmd.append("--allow-home")
    try:
        proc = subprocess.run(
            cmd,
            input=build_prompt(template, session, first, last, written),
            text=True,
            capture_output=True,
            timeout=parse_duration(args.max_time) + 120,
        )
    except subprocess.TimeoutExpired:
        log(f"{session.label}：超过硬超时，本次不推进")
        return None
    if tail(proc.stderr):
        log(f"{session.label}：omp stderr\n{tail(proc.stderr)}")
    if proc.returncode != 0:
        log(f"{session.label}：omp 退出码 {proc.returncode}，本次不推进")
        return None
    try:
        result = json.loads(proc.stdout)
    except ValueError:
        log(f"{session.label}：omp 输出不是 JSON，本次不推进")
        return None
    if (
        not isinstance(result, dict)
        or not isinstance(result.get("turns_read"), int)
        or not isinstance(result.get("items"), list)
        or not all(isinstance(item, str) for item in result["items"])
    ):
        log(f"{session.label}：yield 结果结构不对，本次不推进")
        return None
    return result


def main() -> int:
    parser = argparse.ArgumentParser(description="把 omp 会话新增轮次蒸馏进 Hindsight")
    parser.add_argument("--prompt", type=Path, required=True, help="蒸馏提示词模板")
    parser.add_argument("--schema", type=Path, required=True, help="yield 结果的 JSON Schema")
    parser.add_argument("--state-dir", type=Path, required=True, help="高水位状态文件所在目录")
    parser.add_argument("--model", required=True, help="无头 omp 使用的模型")
    parser.add_argument("--max-time", default="20m", help="单个会话的 omp 运行上限")
    parser.add_argument("--max-cost", type=float, default=1.0, help="单个会话的模型花费上限（美元）")
    parser.add_argument("--max-turns", type=int, default=60, help="单个会话一次最多处理的轮数")
    parser.add_argument("--max-sessions", type=int, default=12, help="一次运行最多处理的会话数")
    parser.add_argument("--min-turns", type=int, default=2, help="新增轮数达到多少才蒸馏")
    parser.add_argument("--grace", type=float, default=300, help="会话静置多少秒后才处理")
    parser.add_argument(
        "--init-since",
        default="now",
        help="首次运行建立状态时，此时刻（epoch 秒或 ISO 8601）之后仍活动的会话从头蒸馏",
    )
    parser.add_argument("--dry-run", action="store_true", help="只列出将要处理的会话，不运行也不写状态")
    args = parser.parse_args()

    omp = find_omp()
    if omp is None:
        log("未找到 omp，无需处理")
        return 0
    if not hindsight_enabled(omp):
        log("omp 的 memory.backend 不是 hindsight，无需处理")
        return 0

    sessions_root = Path.home() / ".omp" / "agent" / "sessions"
    sessions = scan_sessions(sessions_root) if sessions_root.is_dir() else []
    state_path = args.state_dir / "state.json"
    state = load_state(state_path)
    first_run = state is None
    if first_run:
        state = initial_state(sessions, time.time() if args.init_since == "now" else parse_since(args.init_since))
        log(f"首次运行：记录 {len(sessions)} 个会话的当前轮数")

    prune(state, sessions)
    todo = pending(sessions, state, args.min_turns, args.grace, time.time())[: args.max_sessions]
    if args.dry_run:
        for session in todo:
            done = state["sessions"].get(session.id, {}).get("turns", 0)
            print(f"{session.label}｜{session.cwd}｜第 {done + 1}–{min(session.turns, done + args.max_turns)} 轮")
        return 0
    if first_run:
        save_state(state_path, state)
    if not todo:
        log("没有新增轮次的会话")
        return 0
    template = args.prompt.read_text(encoding="utf-8")

    written: list[str] = []
    failed = skipped = 0
    for session in todo:
        rec = state["sessions"].setdefault(session.id, {"cwd": session.cwd, "turns": 0})
        done = rec["turns"]
        last = min(session.turns, done + args.max_turns)
        if not os.path.isdir(session.cwd):
            log(f"{session.label}：目录已不存在（{session.cwd}），跳过")
            rec["turns"] = session.turns
            skipped += 1
            save_state(state_path, state)
            continue
        if rec.get("failures", 0) >= FAILURES_BEFORE_SKIP:
            log(f"{session.label}：第 {done + 1}–{last} 轮连续失败 {rec['failures']} 次，跳过这段")
            rec["turns"] = last
            rec["failures"] = 0
            skipped += 1
            save_state(state_path, state)
            continue
        result = distil(omp, args, session, done + 1, last, written, template)
        if result is None:
            rec["failures"] = rec.get("failures", 0) + 1
            failed += 1
            save_state(state_path, state)
            continue
        read = max(done, min(result["turns_read"], last))
        rec["turns"] = read
        rec["failures"] = 0
        written.extend(result["items"])
        log(f"{session.label}：第 {done + 1}–{read} 轮处理完成，写入 {len(result['items'])} 条")
        for item in result["items"]:
            log(f"  - {item}")
        save_state(state_path, state)

    log(f"结束：处理 {len(todo) - failed - skipped} 个会话，写入 {len(written)} 条；失败 {failed} 个，跳过 {skipped} 个")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
