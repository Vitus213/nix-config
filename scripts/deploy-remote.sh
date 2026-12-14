#!/usr/bin/env bash
# deploy.sh 用单引号传给远端登录 shell，正文用双引号。
set -euo pipefail
umask 077
kind=$1 host=$2 mode=$3
repo=$HOME/nix-config
main=refs/remotes/origin/main
if [[ $kind == darwin ]]; then
  git=/usr/bin/git
else
  git=git
  [[ $(hostname) == "$host" ]] || { echo "Expected host $host" >&2; exit 1; }
  # 从选择提交到 rebuild 返回都持锁，避免较早的部署在新版本之后切换。
  common=$(git -C "$repo" rev-parse --path-format=absolute --git-common-dir)
  exec 9>"$common/deploy.lock"
  flock -n 9 || { echo "Another deployment is running" >&2; exit 1; }
fi
"$git" -C "$repo" fetch --quiet origin "refs/heads/main:$main"
revision=$("$git" -C "$repo" rev-parse --verify "$main^{commit}")

if [[ $kind == darwin ]]; then
  driver=$(/usr/bin/mktemp /tmp/deploy-artemis.XXXXXXXX)
  trap "rm -f -- \"\$driver\"" EXIT
  "$git" -C "$repo" show "$revision:scripts/deploy-artemis.sh" >"$driver"
  /usr/bin/caffeinate -is /bin/sh "$driver" "$mode" "$revision"
  exit 0
fi

checkout=$4
if [[ -e $checkout || -L $checkout ]]; then
  [[ ! -L $checkout && -f $checkout/.git && $(git -C "$checkout" rev-parse --path-format=absolute --git-common-dir) == "$common" ]] || {
    echo "Unexpected deployment checkout: $checkout" >&2; exit 1;
  }
  changes=$(git -C "$checkout" status --porcelain --untracked-files=all)
  [[ -z $changes ]] || { echo "Local changes in $checkout" >&2; exit 1; }
  git -C "$checkout" switch --quiet --detach "$revision"
else
  # 重启清空 /tmp 后登记可能仍在。单次 --force 只恢复缺失且未锁定的检出。
  git -C "$repo" worktree add --quiet --force --detach "$checkout" "$revision"
fi
printf "%s %s (%s)\n" "$host" "$revision" "$checkout"
[[ $mode != sync ]] || exit 0
cd "$checkout"
flags=(--flake "$checkout#$host" --no-update-lock-file)
if [[ $mode == debug ]]; then
  flags+=(--show-trace --verbose)
  mode=switch
fi
case $mode in
  build|dry-build) nixos-rebuild "$mode" "${flags[@]}" ;;
  switch) sudo -n nixos-rebuild switch "${flags[@]}" ;;
  boot|test|dry-activate) sudo nixos-rebuild "$mode" "${flags[@]}" ;;
  *) echo "Invalid remote mode: $mode" >&2; exit 2 ;;
esac
if [[ $mode == switch || $mode == boot ]]; then
  printf "System profile: %s\n" "$(readlink /nix/var/nix/profiles/system)"
fi
