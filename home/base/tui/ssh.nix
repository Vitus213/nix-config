{
  config,
  lib,
  pkgs,
  myvars,
  osConfig ? null,
  ...
}:
let
  sshConfigPath = "${config.home.homeDirectory}/.ssh/config";
  materializedMarker = "# home-manager-materialized-ssh-config";
  cfg = config.modules.ssh;
  lanHosts = myvars.networking.hostsAddr;
  tailnetHosts = lib.filterAttrs (_: val: val ? tailnet) lanHosts;
  hasRomanticKey = osConfig != null && ((osConfig.age.secrets or { }) ? "ssh-key-romantic");
in
{
  # Secret-free hosts (e.g. `generic`) disable this to drop the homelab block:
  # its IdentityFile /etc/agenix/ssh-key-romantic does not exist there.
  options.modules.ssh.homelab.enable = lib.mkOption {
    type = lib.types.bool;
    default = true;
    description = ''
      Whether to include the homelab `192.168.* *-lan` block (ForwardAgent +
      homelab IdentityFile) in the generated ~/.ssh/config.
    '';
  };

  config = {
    programs.ssh = {
      enable = true;

      # default config
      enableDefaultConfig = false;
      settings = {
        "*" = {
          ForwardAgent = false;
          # "a private key that is used during authentication will be added to ssh-agent if it is running"
          AddKeysToAgent = "yes";
          Compression = true;
          ServerAliveInterval = 0;
          ServerAliveCountMax = 3;
          HashKnownHosts = false;
          UserKnownHostsFile = "~/.ssh/known_hosts";
          ControlMaster = "no";
          ControlPath = "~/.ssh/master-%r@%n:%p";
          ControlPersist = "no";
        };

        # Route GitHub SSH through its HTTPS endpoint when TCP/22 is unavailable.
        "github.com" = {
          HostName = "ssh.github.com";
          Port = 443;
          User = "git";
          HostKeyAlias = "github.com";
        };

        "eric-kvm-dev" = {
          User = myvars.username;
          IdentityFile = "~/.ssh/id_ed25519";
          IdentitiesOnly = true;
          ProxyCommand = "${pkgs.google-cloud-sdk}/bin/gcloud compute start-iap-tunnel 10.99.0.2 22 --listen-on-stdin --project boxlite-dev-project --region us-east5 --network kvm-dev --dest-group eric-kvm-dev-ssh --account vitus.zhang@polygala.ai --verbosity=warning";
        };

        "j1900" = {
          HostName = lanHosts.j1900.ipv4;
          User = myvars.username;
          ForwardAgent = false;
        };

        "lab" = {
          HostName = "100.64.0.4";
          Port = 2222;
          User = "dragonos";
          IdentityFile = "~/.ssh/id_ed25519";
          IdentitiesOnly = true;
          ForwardAgent = false;
          HostKeyAlias = "dragonos-lab-openssh";
          UserKnownHostsFile = "~/.ssh/known_hosts_lab";
          StrictHostKeyChecking = true;
        };

        # 13t - Tailscale 网段（100.64/10）主机，SSH 端口 8022
        "13t" = {
          HostName = "100.64.0.107";
          User = myvars.username;
          Port = 8022;
        };
      }
      # `<host>` 走 Tailnet 固定地址，`<host>-lan` 保留局域网地址；地址表见 vars/networking.nix
      // lib.listToAttrs (
        lib.flatten (
          lib.mapAttrsToList (host: val: [
            {
              name = host;
              value = {
                HostName = val.tailnet;
                User = myvars.username;
              };
            }
            {
              name = "${host}-lan";
              value = {
                HostName = val.ipv4;
                User = myvars.username;
              };
            }
          ]) tailnetHosts
        )
      )
      // lib.optionalAttrs cfg.homelab.enable {
        "192.168.* *-lan" = {
          # "allow to securely use local SSH agent to authenticate on the remote machine."
          # "It has the same effect as adding cli option `ssh -A user@host`"
          ForwardAgent = true;
          # "romantic holds my homelab~"；仅在实际声明该 secret 的主机写入该 IdentityFile，
          # 避免在 artemis/hermes 等主机指向不存在路径。局域网电脑（如 artemis）只授权
          # mainSshAuthorizedKeys，需再带上本机 id_ed25519。
          # Host 块按命令行别名匹配，`<host>-lan` 不命中 192.168.*，需一并列入。
          IdentityFile = lib.optional hasRomanticKey "/etc/agenix/ssh-key-romantic" ++ [
            "~/.ssh/id_ed25519"
          ];
          IdentitiesOnly = true;
        };
      };
    };

    # OpenSSH rejects ~/.ssh/config when the Nix store owner is not root or the
    # current user. Materialize the generated config as a user-owned regular file.
    home.activation.prepareMaterializedSshConfig = lib.hm.dag.entryBefore [ "checkLinkTargets" ] ''
      target="${sshConfigPath}"

      if [ -f "$target" ] && [ ! -L "$target" ] \
        && ${pkgs.gnugrep}/bin/grep -qxF '${materializedMarker}' "$target"; then
        ${pkgs.coreutils}/bin/rm -f "$target"
      fi
    '';

    home.activation.materializeSshConfig = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
      target="${sshConfigPath}"

      if [ -L "$target" ]; then
        tmp="$target.tmp.$$"
        {
          printf '%s\n' '${materializedMarker}'
          ${pkgs.coreutils}/bin/cat "$target"
        } > "$tmp"
        ${pkgs.coreutils}/bin/chmod 0600 "$tmp"
        ${pkgs.coreutils}/bin/mv -f "$tmp" "$target"
      fi
    '';
  };
}
