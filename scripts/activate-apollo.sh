#!/usr/bin/env bash
# 以 vitus 构建 apollo toplevel，再用 ~/.secrets/apollo-sudo-password 完成 sudo 激活。
# 供代理使用；人工部署仍走 `just local`（交互式 sudo）。
# 等价于 `nixos-rebuild switch` 的最后两步：登记 system profile，再 switch-to-configuration。
#
# 用法：scripts/activate-apollo.sh             # 构建并切换
#       scripts/activate-apollo.sh <toplevel>  # 只激活已构建的 toplevel
#       APOLLO_SUDO_PASSWORD_FILE=<文件> ...   # 密文尚未部署时的首次切换
set -euo pipefail

password_file="${APOLLO_SUDO_PASSWORD_FILE:-$HOME/.secrets/apollo-sudo-password}"

if [ "$#" -gt 0 ]; then
  toplevel="$(readlink -f "$1")"
else
  repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
  cd "$repo_root"
  nix build .#nixosConfigurations.apollo.config.system.build.toplevel --no-update-lock-file --out-link /tmp/apollo-toplevel
  toplevel="$(readlink -f /tmp/apollo-toplevel)"
fi

case "$toplevel" in
  /nix/store/*-nixos-system-apollo-*) ;;
  *)
    echo "not an apollo system toplevel: $toplevel" >&2
    exit 1
    ;;
esac

if [ ! -r "$password_file" ]; then
  echo "cannot read $password_file; is the agenix secret deployed?" >&2
  exit 1
fi

echo "activating $toplevel"
# -k 忽略已缓存的 sudo 凭据，强制从 stdin 读密码；内层命令关闭 stdin，读不到密码文件的剩余内容。
sudo -S -k -p '' sh -c '
  exec 0</dev/null
  nix-env -p /nix/var/nix/profiles/system --set "$1" &&
  NIXOS_INSTALL_BOOTLOADER=1 exec "$1/bin/switch-to-configuration" switch
' _ "$toplevel" < "$password_file"
