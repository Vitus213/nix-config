#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

sandbox=$(mktemp -d)
trap 'rm -rf -- "$sandbox"' EXIT
# 一次求值取得真实登记。后续所有构建、提权、连接和激活只记录参数。
nix eval --raw --no-update-lock-file --no-allow-import-from-derivation .#deploymentTargets \
  --apply 'hosts: builtins.concatStringsSep "" (builtins.attrValues (builtins.mapAttrs (name: kind: name + " " + kind + "\n") hosts))' \
  >"$sandbox/hosts"
export HOME="$sandbox" XDG_STATE_HOME="$sandbox/state" PATH="$sandbox:$PATH"
result=$XDG_STATE_HOME/nix-config/hermes/result
mkdir -p "$result"
cat >"$sandbox/record" <<'EOF'
#!/usr/bin/env bash
set -eu
cmd=${0##*/}
if [[ $cmd == nix && $3 == eval ]]; then
  while read -r host kind; do
    if [[ ${!#} == ".#deploymentTargets.$host" ]]; then printf '%s' "$kind"; exit 0; fi
  done <"$HOME/hosts"
  exit 1
fi
if [[ $cmd == ssh ]]; then set -- "$1" "$4"; fi
printf '%s\n' "$cmd${*:+ $*}" >>"$HOME/actions"
exit "${DEPLOY_EXIT:-0}"
EOF
chmod +x "$sandbox/record"
for cmd in nix nixos-rebuild ssh sudo; do ln -s record "$sandbox/$cmd"; done
ln -s "$sandbox/record" "$result/activate"

check() {
  local expected=$1 actions=$2 status=0
  shift 2
  : >"$sandbox/actions"
  bash scripts/deploy.sh "$@" >"$sandbox/output" 2>&1 || status=$?
  if [[ $status != "$expected" || $(<"$sandbox/actions") != "$actions" ]]; then
    printf 'Deployment %s: expected exit %s and [%s], got exit %s\n' "$*" "$expected" "$actions" "$status" >&2
    cat "$sandbox/output" "$sandbox/actions" >&2
    exit 1
  fi
}

check_plan() {
  local expected_cmd=$1 status=0 actual
  shift
  : >"$sandbox/actions"
  bash scripts/deploy.sh --plan "$@" >"$sandbox/output" 2>&1 || status=$?
  actual=$(tail -n 1 "$sandbox/output")
  actual=${actual% }
  if [[ $status != 0 || -s $sandbox/actions || $actual != "$expected_cmd" ]]; then
    printf 'Deployment plan %s: expected [%s], got exit %s and [%s]\n' "$*" "$expected_cmd" "$status" "$actual" >&2
    cat "$sandbox/output" "$sandbox/actions" >&2
    exit 1
  fi
}

for mode in build dry-build test boot dry-activate switch; do
  flags=--no-update-lock-file
  if [[ $mode != build && $mode != dry-build ]]; then flags+=' --sudo'; fi
  check 0 "nixos-rebuild $mode --flake .#apollo $flags" local apollo "$mode"
done
check 0 'nixos-rebuild switch --flake .#apollo --no-update-lock-file --show-trace --verbose --sudo' local apollo debug
build="nix --extra-experimental-features nix-command flakes build .#homeConfigurations.hermes.activationPackage --out-link $result --no-update-lock-file"
check 0 "$build" local hermes build
check 0 "$build"$'\nactivate' local hermes switch
DEPLOY_EXIT=23 check 23 "$build" local hermes switch
check 2 '' local apollo build-extra
check 2 '' remote athena switch-extra
check 2 '' remote artemis boot
check 2 '' local hermes test
check 2 '' remote hermes build
check 0 '' --plan local apollo switch
check 0 '' --plan remote athena switch
check 0 'ssh -t vitus@athena' remote athena test
DEPLOY_EXIT=24 check 24 'ssh -T vitus@athena' remote athena build
for mode in sync build switch; do
  check_plan "/usr/bin/caffeinate -is /bin/sh scripts/deploy-artemis.sh $mode" local artemis "$mode"
done
check 0 'ssh -t artemis' remote artemis switch
check 0 'ssh -t artemis' remote artemis debug
check 0 'ssh -T artemis' remote artemis build
check 0 'ssh -T artemis' remote artemis sync

# 远程 NixOS 驱动依赖 Linux 的 flock。临时仓库用自己作为本地 origin。
if [[ $(uname -s) == Linux ]]; then
  while read -r var; do unset "$var"; done < <(git rev-parse --local-env-vars)
  export GIT_CONFIG_NOSYSTEM=1 GIT_ALLOW_PROTOCOL=file XDG_CONFIG_HOME="$sandbox/config"
  repo=$sandbox/nix-config
  checkout=$sandbox/deploy
  git init -q -b main "$repo"
  git -C "$repo" -c user.name=test -c user.email=test@example.org commit -qm initial --allow-empty
  git -C "$repo" remote add origin .
  sync_checkout() { bash scripts/deploy-remote.sh nixos "$(hostname)" sync "$checkout"; }
  sync_checkout
  mv "$checkout" "$sandbox/old"
  sync_checkout
  [[ $(git -C "$checkout" rev-parse HEAD) == "$(git -C "$repo" rev-parse main)" ]]
  echo keep >"$checkout/unsaved"
  if sync_checkout 2>"$sandbox/error"; then echo 'Accepted dirty checkout' >&2; exit 1; fi
  [[ $(<"$checkout/unsaved") == keep ]]
  git -C "$repo" worktree lock "$checkout"
  mv "$checkout" "$sandbox/locked"
  if sync_checkout 2>"$sandbox/error"; then echo 'Replaced locked checkout' >&2; exit 1; fi
  [[ ! -e $checkout ]]
fi
printf 'Deployment mode checks passed\n'
