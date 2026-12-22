set shell := ["bash", "-euo", "pipefail", "-c"]
set positional-arguments

default:
    @just --list

# 检查包源、求值与部署模式，可单独选择 linux、darwin 或 deploy
[group('check')]
test scope="all":
    @bash scripts/test.sh "$1"

# 与 CI 相同的只读 nixfmt、typos 和 Prettier 检查
[group('check')]
lint:
    nix build ".#checks.$(nix eval --impure --raw --expr builtins.currentSystem).pre-commit-check" --no-link --no-update-lock-file --print-build-logs

[group('check')]
check: test lint
    if [[ $(uname -s) == Linux ]]; then nix build .#checks.x86_64-linux.pam-files --no-link --no-update-lock-file --print-build-logs; fi

[group('check')]
fmt:
    rg --files -0 -g '*.nix' | xargs -0 nixfmt --width=100

# 列出可用主机及其部署方式
[group('deploy')]
hosts:
    @nix eval --json --no-update-lock-file .#deploymentTargets

# 打印命令，不连接远端或激活系统。scope 可选 local 或 remote
[group('deploy')]
plan host="" mode="switch" scope="local":
    @bash scripts/deploy.sh --plan "$3" "$1" "$2"

# Linux 按 NIXCFG_HOSTNAME 或 hostname 选配置，macOS 部署 Artemis
[group('deploy')]
local mode="switch":
    @bash scripts/deploy.sh local "" "$1"

[group('deploy')]
local-host host mode="switch":
    @bash scripts/deploy.sh local "$1" "$2"

# 从目标机的 origin/main 取一个提交，使用独立检出
[group('deploy')]
remote-host host mode="switch":
    @bash scripts/deploy.sh remote "$1" "$2"

[macos]
[group('deploy')]
darwin-rollback:
    sudo -H /run/current-system/sw/bin/darwin-rebuild --rollback

[group('nix')]
up:
    nix flake update

[group('nix')]
upp +inputs:
    nix flake update "$@"

[group('nix')]
up-nix: (upp 'nixpkgs' 'nixpkgs-darwin')

# 检查、提交并推送 my-secrets，更新 flake.lock 并单独提交（不自动 push nix-config）
[group('nix')]
sync-secrets msg="chore: update secrets":
    #!/usr/bin/env bash
    set -euo pipefail
    repo_root="$(git -C {{quote(justfile_directory())}} rev-parse --show-toplevel)"
    s="${MY_SECRETS_DIR:-$repo_root/../my-secrets}"
    g() { git -C "$s" "$@"; }
    g rev-parse --is-inside-work-tree >/dev/null 2>&1 || { echo "my-secrets 不是有效 git 仓库: $s" >&2; exit 1; }
    branch="$(g branch --show-current)"
    [[ "$branch" == main ]] || { echo "my-secrets 当前分支为 '$branch'，请先切到 main" >&2; exit 1; }
    g fetch --quiet origin
    behind="$(g rev-list --count HEAD..origin/main)"
    [[ "$behind" == 0 ]] || { echo "my-secrets 落后 origin/main $behind 个提交，请先同步" >&2; exit 1; }
    git -C "$repo_root" diff --quiet -- flake.lock && git -C "$repo_root" diff --cached --quiet -- flake.lock || {
      echo "nix-config 的 flake.lock 已有未提交改动，请先处理" >&2; exit 1;
    }
    (cd "$s" && just check)
    if [[ -n "$(g status --porcelain)" ]]; then
      g status --short
      g add -A
      g commit -m {{quote(msg)}}
    fi
    [[ "$(g rev-list --count origin/main..HEAD)" == 0 ]] || g push origin main
    (cd "$repo_root" && nix flake update mysecrets)
    if ! git -C "$repo_root" diff --quiet -- flake.lock; then
      git -C "$repo_root" commit --only flake.lock -m "chore(flake): update mysecrets"
      echo "已更新并提交 flake.lock（当前 HEAD: $(git -C "$repo_root" rev-parse --short HEAD)）；如需推送请运行: git push"
    else
      echo "flake.lock 已是最新，无需更新（当前 HEAD: $(git -C "$repo_root" rev-parse --short HEAD)）；如需推送请运行: git push"
    fi

[group('nix')]
override-pkgs hash:
    nix flake update nixpkgs --override-input nixpkgs "github:NixOS/nixpkgs/$1"

[group('nix')]
shell:
    nix shell nixpkgs#git nixpkgs#neovim

[group('nix')]
repl:
    nix repl -f flake:nixpkgs

[group('maintenance')]
history:
    nix profile history --profile /nix/var/nix/profiles/system

[group('maintenance')]
clean:
    sudo nix profile wipe-history --profile /nix/var/nix/profiles/system --older-than 7d
    nix profile wipe-history --profile "${XDG_STATE_HOME:-$HOME/.local/state}/nix/profiles/home-manager" --older-than 7d

[group('maintenance')]
gc:
    sudo nix-collect-garbage --delete-older-than 7d
    nix-collect-garbage --delete-older-than 7d

[group('maintenance')]
gcroot:
    ls -al /nix/var/nix/gcroots/auto/

[group('maintenance')]
verify-store:
    nix store verify --all

[group('maintenance')]
repair-store +paths:
    nix store repair "$@"

[macos]
[group('maintenance')]
reset-launchpad:
    defaults write com.apple.dock ResetLaunchPad -bool true
    killall Dock

[group('common')]
path:
    printf '%s\n' "$PATH" | tr ':' '\n'

[linux]
[group('common')]
trace-access app *args:
    { strace -f -t -e trace=file "$@" 2>&1 >/dev/null || true; } | { grep -vE '(/nix/store|/newroot|/proc)' || true; } | sed -nE 's/.*"(\/[^"]+)".*/\1/p' | sort -u

[linux]
[group('common')]
penvof pid:
    sudo cat "/proc/$1/environ" | tr '\0' '\n'

[group('git')]
ggc:
    git reflog expire --expire-unreachable=now --all
    git gc --prune=now

[group('git')]
game:
    git commit --amend -a --no-edit

[group('git')]
gh-login:
    gh auth login -h github.com --skip-ssh-key --git-protocol https --web

[linux]
[group('services')]
list-inactive:
    systemctl list-units --all --state=inactive

[linux]
[group('services')]
list-failed:
    systemctl list-units --all --state=failed

[linux]
[group('services')]
list-systemd:
    systemctl list-units 'systemd-*'
