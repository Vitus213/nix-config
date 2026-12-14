#!/usr/bin/env bash

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/lib/totp-common.sh"

if ! validate_totp_config; then
  notify-send "TOTP" "配置文件不存在或为空：${TOTP_CONFIG_FILE}" -u critical
  exit 1
fi

menu_entries=$(python3 -B "$SCRIPT_DIR/totp-helper.py" names || true)
if [[ -z "$menu_entries" ]]; then
  notify-send "TOTP" "没有可用服务" -u critical
  exit 1
fi

selected=""
if selected=$(pick_from_menu "TOTP" "$menu_entries"); then
  :
else
  rc=$?
  if [[ "$rc" -eq 127 ]]; then
    notify-send "TOTP" "未找到菜单程序，请安装 fuzzel/wofi/rofi/bemenu 之一" -u critical
    exit "$rc"
  fi
  exit 0
fi

if [[ -z "${selected:-}" ]]; then
  exit 0
fi

IFS=$'\t' read -r selected_index _ <<< "$selected"
if [[ ! "$selected_index" =~ ^[0-9]+$ ]]; then
  notify-send "TOTP" "无效选择：${selected}" -u critical
  exit 1
fi

exec "$SCRIPT_DIR/totp-paste.sh" "$selected_index" --copy-only
