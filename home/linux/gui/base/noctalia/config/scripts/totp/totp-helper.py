#!/usr/bin/env python3
"""Parse ~/.config/totp/secrets.conf and compute RFC 6238 / Steam TOTP codes."""

from __future__ import annotations

import base64
import hashlib
import hmac
import json
import os
import re
import struct
import sys
import time
import urllib.parse
from pathlib import Path
from typing import Any

STEAM_ALPHABET = "23456789BCDFGHJKMNPQRTVWXY"
BASE32_RE = re.compile(r"^[A-Z2-7]+=*$")
ALGOS = {
    "sha1": hashlib.sha1,
    "sha256": hashlib.sha256,
    "sha512": hashlib.sha512,
}


def config_path() -> Path:
    env_path = os.environ.get("TOTP_CONFIG_FILE")
    if env_path:
        return Path(env_path).expanduser()
    return Path.home() / ".config" / "totp" / "secrets.conf"


def normalize_base32(raw: str) -> str:
    cleaned = re.sub(r"[\s\-]+", "", raw).upper()
    if not cleaned or len(cleaned) < 16 or not BASE32_RE.match(cleaned):
        raise ValueError("无效 Base32 密钥")
    rem = len(cleaned) % 8
    if rem:
        cleaned += "=" * (8 - rem)
    return cleaned


def parse_spec(raw_spec: str) -> dict[str, Any]:
    spec = raw_spec.strip()
    if not spec:
        raise ValueError("密钥为空")

    if spec.lower().startswith("steam://"):
        secret = normalize_base32(spec[8:])
        return {
            "secret": secret,
            "digits": 5,
            "period": 30,
            "algorithm": "sha1",
            "steam": True,
        }

    if spec.lower().startswith("otpauth://"):
        parsed = urllib.parse.urlparse(spec)
        if parsed.scheme.lower() != "otpauth" or parsed.netloc.lower() != "totp":
            raise ValueError("仅支持 otpauth://totp URI")
        qs = urllib.parse.parse_qs(parsed.query)
        secret_vals = qs.get("secret")
        if not secret_vals or not secret_vals[0]:
            raise ValueError("URI 缺少 secret 参数")
        secret = normalize_base32(secret_vals[0])
        encoder = (qs.get("encoder", [""])[0] or "").strip().lower()
        steam = encoder == "steam"
        digits = int(qs.get("digits", ["5" if steam else "6"])[0])
        period = int(qs.get("period", ["30"])[0])
        algorithm = (qs.get("algorithm", ["sha1"])[0] or "sha1").strip().lower()
        if algorithm not in ALGOS:
            raise ValueError(f"不支持的算法: {algorithm}")
        if digits < 4 or digits > 10:
            raise ValueError(f"不支持的位数: {digits}")
        if period <= 0:
            raise ValueError(f"无效周期: {period}")
        return {
            "secret": secret,
            "digits": digits,
            "period": period,
            "algorithm": algorithm,
            "steam": steam,
        }

    return {
        "secret": normalize_base32(spec),
        "digits": 6,
        "period": 30,
        "algorithm": "sha1",
        "steam": False,
    }


def compute_totp(spec: dict[str, Any], now: int) -> tuple[str, int]:
    key = base64.b32decode(spec["secret"], casefold=True)
    period = spec["period"]
    counter = now // period
    remaining = period - (now % period)
    digest = hmac.new(key, struct.pack(">Q", counter), ALGOS[spec["algorithm"]]).digest()
    offset = digest[-1] & 0x0F
    binary = struct.unpack(">I", digest[offset : offset + 4])[0] & 0x7FFFFFFF

    if spec["steam"]:
        chars = []
        val = binary
        for _ in range(spec["digits"]):
            chars.append(STEAM_ALPHABET[val % len(STEAM_ALPHABET)])
            val //= len(STEAM_ALPHABET)
        return "".join(chars), remaining

    code = str(binary % (10 ** spec["digits"])).zfill(spec["digits"])
    return code, remaining


def format_code(code: str) -> str:
    if len(code) == 6 and code.isdigit():
        return f"{code[:3]} {code[3:]}"
    if len(code) == 8 and code.isdigit():
        return f"{code[:4]} {code[4:]}"
    return code


def remaining_color(remaining: int, period: int) -> str:
    if remaining <= 5:
        return "error"
    if remaining <= min(10, max(6, period // 3)):
        return "tertiary"
    return "primary"


def load_entries(path: Path) -> list[dict[str, Any]]:
    entries: list[dict[str, Any]] = []
    with path.open("r", encoding="utf-8") as fh:
        for raw_line in fh:
            line = raw_line.strip()
            if not line or line.startswith("#") or ":" not in line:
                continue
            label, raw_spec = line.split(":", 1)
            label = label.strip()
            if not label:
                continue
            if "|" in label:
                name, account = (part.strip() for part in label.split("|", 1))
            else:
                name, account = label, ""
            entries.append(
                {
                    "index": len(entries) + 1,
                    "name": name,
                    "account": account,
                    "raw_spec": raw_spec.strip(),
                }
            )
    return entries


def cmd_list() -> int:
    path = config_path()
    now = int(time.time())
    if not path.is_file():
        print(
            json.dumps(
                {
                    "ok": False,
                    "now": now,
                    "error": f"配置文件不存在：{path}",
                    "items": [],
                    "count": 0,
                },
                ensure_ascii=False,
            )
        )
        return 0

    try:
        entries = load_entries(path)
    except OSError as exc:
        print(
            json.dumps(
                {
                    "ok": False,
                    "now": now,
                    "error": f"无法读取配置文件：{exc}",
                    "items": [],
                    "count": 0,
                },
                ensure_ascii=False,
            )
        )
        return 0

    if not entries:
        print(
            json.dumps(
                {
                    "ok": False,
                    "now": now,
                    "error": f"配置为空或格式错误：{path}",
                    "items": [],
                    "count": 0,
                },
                ensure_ascii=False,
            )
        )
        return 0

    items = []
    valid_count = 0
    for entry in entries:
        try:
            spec = parse_spec(entry["raw_spec"])
            code, remaining = compute_totp(spec, now)
            valid_count += 1
            items.append(
                {
                    "index": entry["index"],
                    "name": entry["name"],
                    "account": entry["account"],
                    "code": code,
                    "formatted": format_code(code),
                    "remaining": remaining,
                    "period": spec["period"],
                    "color": remaining_color(remaining, spec["period"]),
                }
            )
        except Exception as exc:
            items.append(
                {
                    "index": entry["index"],
                    "name": entry["name"],
                    "account": entry["account"],
                    "code": "",
                    "formatted": "------",
                    "remaining": 0,
                    "period": 30,
                    "color": "error",
                    "error": str(exc),
                }
            )

    default_remaining = 30 - (now % 30)
    print(
        json.dumps(
            {
                "ok": valid_count > 0,
                "now": now,
                "remaining": default_remaining,
                "period": 30,
                "color": remaining_color(default_remaining, 30),
                "count": len(items),
                "items": items,
                "error": "" if valid_count > 0 else "所有 TOTP 密钥均无效",
            },
            ensure_ascii=False,
        )
    )
    return 0


def cmd_code(index_str: str) -> int:
    path = config_path()
    now = int(time.time())
    if not path.is_file():
        print(json.dumps({"ok": False, "error": f"配置文件不存在：{path}"}, ensure_ascii=False))
        return 1

    try:
        idx = int(index_str)
    except ValueError:
        print(json.dumps({"ok": False, "error": f"无效索引：{index_str}"}, ensure_ascii=False))
        return 1

    entries = load_entries(path)
    if idx < 1 or idx > len(entries):
        print(json.dumps({"ok": False, "error": f"索引超出范围：{idx}/{len(entries)}"}, ensure_ascii=False))
        return 1

    entry = entries[idx - 1]
    try:
        spec = parse_spec(entry["raw_spec"])
        code, remaining = compute_totp(spec, now)
    except Exception as exc:
        print(
            json.dumps(
                {"ok": False, "name": entry["name"], "error": f"{entry['name']}：{exc}"},
                ensure_ascii=False,
            )
        )
        return 3

    print(
        json.dumps(
            {
                "ok": True,
                "index": entry["index"],
                "name": entry["name"],
                "account": entry["account"],
                "code": code,
                "formatted": format_code(code),
                "remaining": remaining,
                "period": spec["period"],
                "color": remaining_color(remaining, spec["period"]),
            },
            ensure_ascii=False,
        )
    )
    return 0


def cmd_names() -> int:
    path = config_path()
    if not path.is_file():
        return 1
    entries = load_entries(path)
    if not entries:
        return 1
    for entry in entries:
        label = f"{entry['name']} ({entry['account']})" if entry["account"] else entry["name"]
        print(f"{entry['index']}\t{label}")
    return 0


def main(argv: list[str]) -> int:
    if len(argv) < 2:
        print("usage: totp-helper.py <list|code <index>|names>", file=sys.stderr)
        return 2
    sub = argv[1]
    if sub == "list":
        return cmd_list()
    if sub == "code" and len(argv) == 3:
        return cmd_code(argv[2])
    if sub == "names":
        return cmd_names()
    print(f"unknown command: {' '.join(argv[1:])}", file=sys.stderr)
    return 2


if __name__ == "__main__":
    raise SystemExit(main(sys.argv))
