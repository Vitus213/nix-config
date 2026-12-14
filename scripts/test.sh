#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

case ${1:-all} in
  all)    bash scripts/test-deploy.sh; target=evalTests ;;
  deploy) exec bash scripts/test-deploy.sh ;;
  linux)  target=evalTestsBySystem.x86_64-linux ;;
  darwin) target=evalTestsBySystem.aarch64-darwin ;;
  *) echo 'Usage: just test [all|linux|darwin|deploy]' >&2; exit 2 ;;
esac

# git grep 返回 1 才表示没有命中。仓库或读取错误也必须让 CI 失败。
if git grep --untracked -nE '(nixpkgs|pkgs)-(stable|master|[0-9]{4})' -- '*.nix'; then
  echo 'Found stable/master Nixpkgs package-source references' >&2
  exit 1
else
  status=$?
  if (( status != 1 )); then exit "$status"; fi
fi

exec nix eval ".#$target" --no-update-lock-file --no-allow-import-from-derivation \
  --show-trace --apply 'passed: assert passed; passed'
