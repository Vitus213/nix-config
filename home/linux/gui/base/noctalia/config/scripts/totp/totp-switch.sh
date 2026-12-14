#!/usr/bin/env bash

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/lib/totp-common.sh"

if ! validate_totp_config; then
  notify-send "TOTP" "配置文件不存在或为空：${TOTP_CONFIG_FILE}" -u critical
  exit 1
fi

next_index=$(switch_to_next_service || true)
if [[ -z "$next_index" ]]; then
  notify-send "TOTP" "切换服务失败" -u critical
  exit 1
fi

if ! payload=$(python3 -B "$SCRIPT_DIR/totp-helper.py" code "$next_index"); then
  err=$(printf '%s' "$payload" | jq -r '.error // "验证码生成失败"' 2>/dev/null || echo "验证码生成失败")
  notify-send "TOTP" "$err" -u critical
  exit 1
fi

readarray -t fields < <(
  printf '%s' "$payload" | jq -r '.name // "", .code // "", ((.remaining // 0) | tostring)'
)
service_name="${fields[0]:-}"
totp_code="${fields[1]:-}"
remaining="${fields[2]:-0}"

if [[ -z "$totp_code" ]]; then
  notify-send "TOTP" "验证码生成失败：${service_name}" -u critical
  exit 1
fi

notify-send "TOTP" "已切换到: ${service_name}\n验证码: ${totp_code}\n剩余: ${remaining}s" -t 3000
