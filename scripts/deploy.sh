#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

fail() { echo "$1" >&2; exit 2; }
plan=false
if [[ ${1:-} == --plan ]]; then plan=true; shift; fi
run() {
  if $plan; then
    printf '%q ' "$@"
    printf '\n'
  else
    "$@"
  fi
}

[[ $# == 3 ]] || fail 'Usage: deploy.sh [--plan] local|remote host mode'
scope=$1 host=$2 mode=$3
case $scope in
  local)
    if [[ -z $host ]]; then
      if [[ $(uname -s) == Darwin ]]; then host=artemis; else host=${NIXCFG_HOSTNAME:-$(hostname)}; fi
    fi ;;
  remote) ;;
  *) fail 'Scope must be local or remote' ;;
esac
[[ $host =~ ^[a-zA-Z0-9][a-zA-Z0-9_-]*$ ]] || fail 'Invalid host name'
kind=$(nix --extra-experimental-features 'nix-command flakes' eval --raw --no-update-lock-file ".#deploymentTargets.$host")
case "$kind:$mode" in
  nixos:boot|nixos:test|nixos:dry-activate|nixos:dry-build|home:dry-build|darwin:sync) ;;
  nixos:sync) [[ $scope == remote ]] || fail 'sync needs a remote checkout' ;;
  nixos:switch|nixos:build|nixos:debug|home:switch|home:build|home:debug|darwin:switch|darwin:build|darwin:debug) ;;
  nixos:default|home:default|darwin:default) mode=switch ;;
  *) fail "Unsupported $kind mode: $mode" ;;
esac
printf '%s %s (%s) / %s\n' "$scope" "$host" "$kind" "$mode"

if [[ $scope == remote ]]; then
  [[ $kind != home ]] || fail 'Use just local inside the Home Manager host'
  # 远端登录 shell 可能是 Nushell。明确用 bash 执行，并给交互式 sudo 保留 stdin。
  terminal=-T
  case "$kind:$mode" in
    darwin:switch|darwin:debug|nixos:boot|nixos:test|nixos:dry-activate) terminal=-t ;;
  esac
  destination=$host
  remote_args="$kind $host $mode"
  if [[ $kind == nixos ]]; then
    destination="vitus@$host"
    remote_args+=" /tmp/nixcfg-deploy"
  fi
  if $plan; then
    printf 'ssh %s -o BatchMode=yes %s  [scripts/deploy-remote.sh %s, origin/main]\n' \
      "$terminal" "$destination" "$remote_args"
  else
    # 兼容 Bash、zsh 和 Nushell 登录 shell，脚本不占用 sudo 的终端输入。
    driver=$(<scripts/deploy-remote.sh)
    [[ $driver != *"'"* ]] || fail 'Remote script contains a single quote'
    exec ssh "$terminal" -o BatchMode=yes "$destination" "bash -c '$driver' deploy $remote_args"
  fi
  exit 0
fi

if [[ $kind == darwin ]]; then
  [[ $host == artemis ]] || fail 'Darwin deployment requires Artemis'
  run /usr/bin/caffeinate -is /bin/sh scripts/deploy-artemis.sh "$mode"
  exit 0
fi

flags=(--no-update-lock-file)
if [[ $mode == debug ]]; then
  flags+=(--show-trace --verbose)
  mode=switch
fi
case $kind in
  nixos)
    if [[ $mode != build && $mode != dry-build ]]; then flags+=(--sudo); fi
    run nixos-rebuild "$mode" --flake ".#$host" "${flags[@]}"
    if ! $plan && [[ $mode == switch || $mode == boot ]]; then
      printf 'System profile: %s\n' "$(readlink /nix/var/nix/profiles/system)"
    fi ;;
  home)
    target=".#homeConfigurations.$host.activationPackage"
    if [[ $mode == dry-build ]]; then
      run nix --extra-experimental-features 'nix-command flakes' build "$target" --dry-run "${flags[@]}"
    else
      # 将构建产物保留为 GC root，激活本次实际构建的版本。
      result="${XDG_STATE_HOME:-$HOME/.local/state}/nix-config/$host/result"
      run mkdir -p "${result%/*}"
      run nix --extra-experimental-features 'nix-command flakes' build "$target" --out-link "$result" "${flags[@]}"
      if [[ $mode == switch ]]; then run "$result/activate"; fi
    fi ;;
  *) fail "Unknown deployment type: $kind" ;;
esac
