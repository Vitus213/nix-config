#!/usr/bin/env bash

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/lib/totp-common.sh"

index="${1:-}"
mode="${2:-paste}"

if [[ -z "$index" ]]; then
  if ! validate_totp_config; then
    notify-send "TOTP" "配置文件不存在或为空：${TOTP_CONFIG_FILE}" -u critical
    exit 1
  fi
  index="$(get_current_index)"
fi

if [[ ! "$index" =~ ^[0-9]+$ ]]; then
  notify-send "TOTP" "无效的服务索引：${index}" -u critical
  exit 1
fi

if ! payload=$(python3 -B "$SCRIPT_DIR/totp-helper.py" code "$index"); then
  err=$(printf '%s' "$payload" | jq -r '.error // "生成验证码失败"' 2>/dev/null || echo "生成验证码失败")
  notify-send "TOTP" "$err" -u critical
  exit 1
fi

readarray -t fields < <(
  printf '%s' "$payload" | jq -r '.name // "", .code // ""'
)
service_name="${fields[0]:-}"
totp_code="${fields[1]:-}"

if [[ -z "$totp_code" ]]; then
  notify-send "TOTP" "生成验证码失败：${service_name}" -u critical
  exit 1
fi

set_current_index "$index" >/dev/null 2>&1 || true

if ! copy_totp_to_clipboard "$totp_code"; then
  notify-send "TOTP" "复制验证码失败：${service_name}" -u critical
  exit 1
fi

if command -v noctalia >/dev/null 2>&1; then
  noctalia msg plugin vitus/desktop:totp focused copied >/dev/null 2>&1 || true
fi

if [[ "$mode" == "--copy-only" ]]; then
  exit 0
fi

# Give the attached panel a brief window to close and keep focus on the target app.
sleep "${TOTP_PASTE_DELAY:-0.12}"

paste_totp_code "$totp_code" || true
