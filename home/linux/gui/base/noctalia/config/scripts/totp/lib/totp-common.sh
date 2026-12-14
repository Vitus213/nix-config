#!/usr/bin/env bash

set -euo pipefail

TOTP_CONFIG_FILE="${TOTP_CONFIG_FILE:-$HOME/.config/totp/secrets.conf}"
TOTP_CURRENT_INDEX_FILE="${TOTP_CURRENT_INDEX_FILE:-$HOME/.config/totp/current_index}"

validate_totp_config() {
  if [[ ! -f "$TOTP_CONFIG_FILE" ]] || [[ ! -s "$TOTP_CONFIG_FILE" ]]; then
    return 1
  fi

  local services
  services=$(grep -v '^#' "$TOTP_CONFIG_FILE" | grep ':' || true)
  [[ -n "$services" ]]
}

get_totp_services() {
  if ! validate_totp_config; then
    return 1
  fi

  grep -v '^#' "$TOTP_CONFIG_FILE" | grep ':'
}

pick_from_menu() {
  local prompt="$1"
  local entries="$2"

  if command -v fuzzel >/dev/null 2>&1; then
    printf "%s" "$entries" | fuzzel --dmenu --prompt "${prompt}> "
  elif command -v wofi >/dev/null 2>&1; then
    printf "%s" "$entries" | wofi --dmenu -p "${prompt}> "
  elif command -v rofi >/dev/null 2>&1; then
    printf "%s" "$entries" | rofi -dmenu -p "${prompt}> "
  elif command -v bemenu >/dev/null 2>&1; then
    printf "%s" "$entries" | bemenu -p "${prompt}> "
  else
    return 127
  fi
}

get_current_index() {
  local current_index=1

  if [[ -f "$TOTP_CURRENT_INDEX_FILE" ]]; then
    current_index=$(cat "$TOTP_CURRENT_INDEX_FILE" 2>/dev/null || echo 1)
  fi

  local total_services
  total_services=$(get_totp_services | wc -l)
  if [[ ! "$current_index" =~ ^[0-9]+$ ]] || [[ "$current_index" -gt "$total_services" ]] || [[ "$current_index" -lt 1 ]]; then
    current_index=1
    mkdir -p "$(dirname "$TOTP_CURRENT_INDEX_FILE")"
    echo "$current_index" > "$TOTP_CURRENT_INDEX_FILE"
  fi

  echo "$current_index"
}

set_current_index() {
  local index="$1"
  local total_services
  total_services=$(get_totp_services | wc -l)

  if [[ ! "$index" =~ ^[0-9]+$ ]] || [[ "$index" -gt "$total_services" ]] || [[ "$index" -lt 1 ]]; then
    return 1
  fi

  mkdir -p "$(dirname "$TOTP_CURRENT_INDEX_FILE")"
  echo "$index" > "$TOTP_CURRENT_INDEX_FILE"
  return 0
}

copy_totp_to_clipboard() {
  local code="$1"
  printf '%s' "$code" | wl-copy >/dev/null 2>&1
}

focused_window_is_xwayland() {
  if ! command -v niri >/dev/null 2>&1 || ! command -v jq >/dev/null 2>&1; then
    return 1
  fi
  local pid comm
  pid=$(niri msg --json focused-window 2>/dev/null | jq -r '.pid // empty' 2>/dev/null || true)
  if [[ -z "$pid" || ! -r "/proc/${pid}/comm" ]]; then
    return 1
  fi
  comm=$(cat "/proc/${pid}/comm" 2>/dev/null || true)
  [[ "$comm" == *xwayland-satel* ]]
}

paste_totp_code() {
  local code="$1"
  # wtype generates a custom virtual-keyboard keymap that xwayland-satellite ignores
  # (mapping keycode 1 to Escape on X11). Route XWayland windows to xdotool instead.
  if focused_window_is_xwayland; then
    if [[ -n "${DISPLAY:-}" ]] && command -v xdotool >/dev/null 2>&1; then
      # First XTEST event on XWayland triggers XkbNewKeyboardNotify device switch and is dropped.
      xdotool keyup Shift_L >/dev/null 2>&1 || true
      sleep 0.03
      if xdotool type --delay 15 -- "$code" >/dev/null 2>&1; then
        return 0
      fi
    fi
    return 1
  fi

  if command -v wtype >/dev/null 2>&1; then
    if wtype -- "$code" >/dev/null 2>&1; then
      return 0
    fi
  fi
  if [[ -n "${DISPLAY:-}" ]] && command -v xdotool >/dev/null 2>&1; then
    if xdotool type --delay 15 -- "$code" >/dev/null 2>&1; then
      return 0
    fi
  fi
  return 1
}

switch_to_next_service() {
  local current_index total_services next_index
  current_index=$(get_current_index)
  total_services=$(get_totp_services | wc -l)
  next_index=$((current_index + 1))

  if [[ "$next_index" -gt "$total_services" ]]; then
    next_index=1
  fi

  set_current_index "$next_index"
  echo "$next_index"
}
