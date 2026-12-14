#!/usr/bin/env -S uv run --script
# /// script
# dependencies = ["cryptography==51.0.1"]
# ///
"""Sync all TOTP entries from j1900 Vaultwarden into my-secrets/totp-secrets.conf.age.

Decrypts the user's Bitwarden/Vaultwarden SQLite database locally using the user's
master password (prompted via getpass, never printed or stored in plaintext), then
encrypts the resulting secrets.conf for all recipients declared in my-secrets/secrets.nix.
"""

from __future__ import annotations

import argparse
import base64
import getpass
import glob
import hashlib
import hmac
import json
import os
import re
import runpy
import sqlite3
import subprocess
import sys
import tempfile
from pathlib import Path
from cryptography.hazmat.primitives import padding
from cryptography.hazmat.primitives.ciphers import Cipher, algorithms, modes

DEFAULT_SECRETS_REPO = Path.home() / "my-secrets"
DEFAULT_BACKUP_ROOT = Path.home() / "backups" / "vaultwarden"
DEFAULT_J1900_SSH_TARGET = os.environ.get("J1900_SSH_TARGET", "root@j1900")


def hkdf_expand_sha256(prk: bytes, info: bytes, length: int = 32) -> bytes:
    """Bitwarden uses HKDF-Expand only (using master_key directly as PRK)."""
    okm = b""
    t = b""
    counter = 1
    while len(okm) < length:
        t = hmac.new(prk, t + info + bytes([counter]), hashlib.sha256).digest()
        okm += t
        counter += 1
    return okm[:length]


def aes256_cbc_decrypt(ciphertext: bytes, key: bytes, iv: bytes) -> bytes:
    decryptor = Cipher(algorithms.AES(key), modes.CBC(iv)).decryptor()
    padded = decryptor.update(ciphertext) + decryptor.finalize()
    unpadder = padding.PKCS7(128).unpadder()
    return unpadder.update(padded) + unpadder.finalize()


def decrypt_enc_string(enc_str: str, enc_key: bytes, mac_key: bytes | None) -> bytes:
    """Decrypt Bitwarden EncString type 0 (AesCbc256_B64) or type 2 (AesCbc256_HmacSha256_B64)."""
    if not enc_str or "." not in enc_str:
        raise ValueError("无效的 Bitwarden 密文格式")
    enc_type_str, payload = enc_str.split(".", 1)
    enc_type = int(enc_type_str)
    parts = payload.split("|")

    if enc_type == 0:
        if len(parts) != 2:
            raise ValueError("Type 0 密文段数异常")
        iv = base64.b64decode(parts[0])
        ct = base64.b64decode(parts[1])
        return aes256_cbc_decrypt(ct, enc_key, iv)

    if enc_type == 2:
        if len(parts) != 3:
            raise ValueError("Type 2 密文段数异常")
        if mac_key is None:
            raise ValueError("Type 2 密文缺少 MAC key")
        iv = base64.b64decode(parts[0])
        ct = base64.b64decode(parts[1])
        mac = base64.b64decode(parts[2])
        expected = hmac.new(mac_key, iv + ct, hashlib.sha256).digest()
        if not hmac.compare_digest(expected, mac):
            raise ValueError("MAC 校验失败（主密码错误或数据损坏）")
        return aes256_cbc_decrypt(ct, enc_key, iv)

    raise ValueError(f"不支持的 Bitwarden 加密类型: {enc_type}")


def derive_master_key(password: str, email: str, kdf_type: int, kdf_iter: int) -> bytes:
    if kdf_type != 0:
        raise ValueError(f"当前脚本仅支持 PBKDF2-SHA256 (kdf_type=0)，检测到 kdf_type={kdf_type}")
    return hashlib.pbkdf2_hmac(
        "sha256",
        password.encode("utf-8"),
        email.strip().lower().encode("utf-8"),
        kdf_iter,
        32,
    )


def unwrap_key(encrypted: str, enc_key: bytes, mac_key: bytes) -> tuple[bytes, bytes]:
    if not encrypted.startswith("2."):
        raise ValueError("无法验证保险库密钥格式")
    key = decrypt_enc_string(encrypted, enc_key, mac_key)
    if len(key) != 64:
        raise ValueError("保险库密钥长度异常")
    return key[:32], key[32:]


def find_latest_backup_db(backup_root: Path) -> Path:
    candidates = sorted(
        glob.glob(str(backup_root / "*" / "*" / "db.sqlite3")),
        key=lambda p: os.path.getmtime(p),
        reverse=True,
    )
    if not candidates:
        candidates = sorted(
            glob.glob(str(backup_root / "*" / "db.sqlite3")),
            key=lambda p: os.path.getmtime(p),
            reverse=True,
        )
    if not candidates:
        raise FileNotFoundError(f"未在 {backup_root} 找到 Vaultwarden db.sqlite3 备份")
    return Path(candidates[0])


def sanitize_label(value: str) -> str:
    return re.sub(r"[\r\n:|]+", " ", value).strip()


def extract_totp_entries(db_path: Path, email_filter: str, password: str) -> list[tuple[str, str, str]]:
    con = sqlite3.connect(f"file:{db_path}?mode=ro", uri=True)
    try:
        row = con.execute(
            "SELECT uuid, email, client_kdf_type, client_kdf_iter, akey FROM users WHERE lower(email) = lower(?)",
            (email_filter,),
        ).fetchone()
        if row is None:
            raise ValueError("数据库中未找到匹配的用户账号")
        user_uuid, email, kdf_type, iterations, akey = row
        master = derive_master_key(password, email, kdf_type, iterations)
        user_keys = unwrap_key(akey, hkdf_expand_sha256(master, b"enc"), hkdf_expand_sha256(master, b"mac"))
        ciphers = con.execute(
            "SELECT name, data, key FROM ciphers WHERE user_uuid = ? AND deleted_at IS NULL AND atype = 1",
            (user_uuid,),
        ).fetchall()
    finally:
        con.close()

    extracted: list[tuple[str, str, str]] = []
    for enc_name, data_json, item_key in ciphers:
        data = json.loads(data_json)
        enc_totp = data.get("totp") or data.get("Totp")
        if not enc_totp:
            continue
        enc_key, mac_key = unwrap_key(item_key, *user_keys) if item_key else user_keys
        name = sanitize_label(decrypt_enc_string(enc_name, enc_key, mac_key).decode("utf-8"))
        enc_user = data.get("username") or data.get("Username")
        account = ""
        if enc_user:
            account = sanitize_label(decrypt_enc_string(enc_user, enc_key, mac_key).decode("utf-8"))
        totp_raw = decrypt_enc_string(enc_totp, enc_key, mac_key).decode("utf-8").strip()
        if not name or name.startswith("#") or not totp_raw or len(totp_raw.splitlines()) != 1:
            raise ValueError("条目无法安全写入 TOTP 配置，已取消同步")
        extracted.append((name, account, totp_raw))

    extracted.sort(key=lambda item: (item[0].lower(), item[1].lower()))
    return extracted


def preserve_local_entries(entries: list[tuple[str, str, str]], out_age: Path) -> None:
    helper = runpy.run_path(str(Path(__file__).resolve().parents[1] / "home/linux/gui/base/noctalia/config/scripts/totp/totp-helper.py"))

    def identity(raw: str) -> dict:
        try:
            spec = helper["parse_spec"](raw)
            helper["compute_totp"](spec, 0)
            return spec
        except (ValueError, OverflowError):
            raise ValueError("存在桌面组件无法解析的 TOTP，保留原密文") from None

    imported = [identity(raw) for _, _, raw in entries]
    if not out_age.exists():
        return
    current = subprocess.run(
        ["age", "-d", "-i", str(Path.home() / ".ssh/id_ed25519"), str(out_age)], capture_output=True,
    )
    if current.returncode:
        raise ValueError("无法读取现有 TOTP，保留原密文")
    for line in current.stdout.decode().splitlines():
        line = line.strip()
        if not line or line.startswith("#"):
            continue
        label, _, raw = line.partition(":")
        if identity(raw) not in imported:
            name, _, account = label.partition("|")
            entries.append((name, account, raw))


def build_secrets_conf(entries: list[tuple[str, str, str]]) -> str:
    name_counts: dict[str, int] = {}
    for name, _, _ in entries:
        key = name.lower()
        name_counts[key] = name_counts.get(key, 0) + 1

    lines = [
        "# TOTP key configuration file",
        "# Synced from j1900 Vaultwarden (format: Name[|Account]:BASE32 or otpauth://totp/...)",
    ]
    for name, account, totp_raw in entries:
        label = f"{name}|{account}" if (account and name_counts[name.lower()] > 1) else name
        lines.append(f"{label}:{totp_raw}")
    return "\n".join(lines) + "\n"


def parse_recipients(secrets_nix: Path, secret_name: str = "totp-secrets.conf.age") -> list[str]:
    expr = f'(import {json.dumps(str(secrets_nix))}).{json.dumps(secret_name)}.publicKeys'
    proc = subprocess.run(
        ["nix", "eval", "--impure", "--json", "--expr", expr],
        capture_output=True,
        text=True,
        check=False,
    )
    if proc.returncode != 0:
        raise ValueError(f"无法通过 nix eval 读取 {secrets_nix} 中的 {secret_name} recipients: {proc.stderr.strip()}")
    recipients = json.loads(proc.stdout)
    if not isinstance(recipients, list) or not recipients:
        raise ValueError(f"{secrets_nix} 中 {secret_name} 的 publicKeys 为空")
    return [str(r) for r in recipients]


def encrypt_for_recipients(plaintext: str, recipients: list[str], out_path: Path) -> None:
    cmd = ["age"]
    for recipient in recipients:
        cmd.extend(["-r", recipient])
    with tempfile.TemporaryDirectory(dir=out_path.parent) as staging:
        tmp_path = Path(staging) / out_path.name
        proc = subprocess.run(
            [*cmd, "-o", str(tmp_path)],
            input=plaintext.encode("utf-8"),
            capture_output=True,
            check=False,
        )
        if proc.returncode != 0:
            raise RuntimeError(f"age 加密失败: {proc.stderr.decode('utf-8', 'replace').strip()}")
        verify = subprocess.run(
            ["age", "-d", "-i", str(Path.home() / ".ssh/id_ed25519"), str(tmp_path)],
            capture_output=True,
        )
        if verify.returncode or verify.stdout != plaintext.encode("utf-8"):
            raise ValueError("本机解密校验失败，保留原密文")
        os.chmod(tmp_path, 0o644)
        tmp_path.replace(out_path)


def fetch_j1900_db(temp_dir: Path) -> Path:
    dest = temp_dir / "db.sqlite3"
    proc = subprocess.run(
        [
            "ssh",
            "-o",
            "BatchMode=yes",
            "-o",
            "ConnectTimeout=10",
            DEFAULT_J1900_SSH_TARGET,
            "set -eu; dir=$(mktemp -d); trap 'rm -f \"$dir/db\"; rmdir \"$dir\"' EXIT; "
            "sqlite3 -readonly /srv/vaultwarden/db.sqlite3 \".backup $dir/db\" && cat \"$dir/db\"",
        ],
        capture_output=True,
        check=False,
    )
    if proc.returncode != 0 or not proc.stdout:
        raise RuntimeError(f"无法从 j1900 拉取实时 Vaultwarden 数据库: {proc.stderr.decode('utf-8', 'replace').strip()}")
    dest.write_bytes(proc.stdout)
    os.chmod(dest, 0o600)
    return dest


def main(argv: list[str]) -> int:
    parser = argparse.ArgumentParser(description="从 j1900 Vaultwarden 同步 TOTP 到 my-secrets/totp-secrets.conf.age")
    parser.add_argument("--db", type=Path, help="指定 Vaultwarden db.sqlite3 路径（默认自动取 ~/backups/vaultwarden 最新备份）")
    parser.add_argument("--live-j1900", action="store_true", help="通过 SSH 从 j1900 拉取最新实时数据库快照")
    parser.add_argument("--email", default="zhzvitus@gmail.com", help="Bitwarden 账号邮箱")
    parser.add_argument("--secrets-repo", type=Path, default=DEFAULT_SECRETS_REPO, help="my-secrets 仓库目录")
    parser.add_argument("--dry-run", action="store_true", help="仅验证解密并打印服务名称列表，不写入任何密文")
    parser.add_argument(
        "--apply-local",
        type=Path,
        help="可选：将生成的配置额外写入指定本地路径（权限 0600），便于在 nixos-rebuild 前即时生效",
    )
    args = parser.parse_args(argv)

    with tempfile.TemporaryDirectory(prefix="vw-totp-sync-") as tmp:
        if args.live_j1900:
            db_path = fetch_j1900_db(Path(tmp))
        elif args.db:
            db_path = args.db.expanduser()
        else:
            db_path = find_latest_backup_db(DEFAULT_BACKUP_ROOT)

        print(f"使用数据库：{db_path}")
        password = getpass.getpass(f"请输入 {args.email} 的 Bitwarden 主密码（不回显）：")
        if not password:
            print("未输入主密码，已取消。", file=sys.stderr)
            return 1

        entries = extract_totp_entries(db_path, args.email, password)

    if not entries:
        print("未在 Vaultwarden 中找到任何 TOTP 条目。", file=sys.stderr)
        return 1

    print(f"已解密 {len(entries)} 条 TOTP（仅显示名称与类型，不显示密钥）：")
    for idx, (name, account, totp_raw) in enumerate(entries, 1):
        kind = "otpauth" if totp_raw.lower().startswith("otpauth://") else (
            "steam" if totp_raw.lower().startswith("steam://") else "base32"
        )
        suffix = f" ({account})" if account else ""
        print(f"  {idx:2d}. {name}{suffix} [{kind}]")

    out_age = args.secrets_repo / "totp-secrets.conf.age"
    count = len(entries)
    preserve_local_entries(entries, out_age)
    print(f"额外保留 {len(entries) - count} 条本地配置，共 {len(entries)} 条。")
    conf_text = build_secrets_conf(entries)

    if args.dry_run:
        print("dry-run 完成，未修改任何文件。")
        return 0

    secrets_nix = args.secrets_repo / "secrets.nix"
    recipients = parse_recipients(secrets_nix)
    encrypt_for_recipients(conf_text, recipients, out_age)
    print(f"已使用 {len(recipients)} 个 recipients 加密写入：{out_age}")

    print("本机解密校验通过（字节完全一致）。")

    if args.apply_local:
        local_path = args.apply_local.expanduser()
        local_path.parent.mkdir(parents=True, exist_ok=True)
        local_path.write_text(conf_text, encoding="utf-8")
        os.chmod(local_path, 0o600)
        print(f"已写入本地预览文件（0600）：{local_path}")

    print("下一步：在 ~/my-secrets 提交并 push，然后在 ~/nix-config 执行 `nix flake update mysecrets` 并重建切换。")
    return 0


if __name__ == "__main__":
    try:
        raise SystemExit(main(sys.argv[1:]))
    except (ValueError, RuntimeError, OSError, sqlite3.Error) as error:
        sys.exit(str(error))
