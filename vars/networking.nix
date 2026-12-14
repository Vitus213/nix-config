{ lib }:
rec {
  # 日常主机单一事实来源：驱动 /etc/ssh/ssh_config、known_hosts 及用户 SSH/备份配置。
  # 配置了 `tailnet` 的主机，`ssh <host>` 默认走固定 Tailnet 地址（在家经局域网直连，
  # 出门跨网可达），`ssh <host>-lan` 保留局域网地址，Tailscale 不可用时使用。
  tailnetDomain = "tailnet.samuka007.top";
  hostsAddr = {
    apollo = {
      ipv4 = "192.168.100.4";
      tailnet = "100.64.0.17";
      publicKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIEMXO6/x1DtOnitqseH1jc34Nf489GCBFAgPAHyoWS7U";
    };
    artemis = {
      ipv4 = "192.168.100.5";
      tailnet = "100.64.0.20";
      publicKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIPno/uSP9Aubo1zCQlZWDq2lif2MGHOTuY0fDnwv9AFY";
    };
    athena = {
      ipv4 = "192.168.100.11";
      # WiFi 备用地址，路由器 DHCP 固定租约
      extraHostNames = [ "192.168.100.12" ];
      tailnet = "100.64.0.18";
      publicKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIPl9yGPLm/Oacc/MiteQswtAgYJI015TtbE0LAP9Chof";
    };
    j1900 = {
      ipv4 = "192.168.100.3";
      publicKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIE9QWImV7ez61ubrDDzhyG9y4AlCl8KYXd2TOWX9iync";
    };
  };

  ssh = {
    # SSH host aliases for the machines in `hostsAddr`
    # this config will be written to /etc/ssh/ssh_config
    #
    # Config format:
    #   Host —  given the pattern used to match against the host name given on the command line.
    #   HostName — specify nickname or abbreviation for host
    #   IdentityFile — the location of your SSH key authentication file for the account.
    # Format in details:
    #   https://www.ssh.com/academy/ssh/config
    extraConfig =
      lib.concatStringsSep "\n" (
        lib.flatten (
          lib.mapAttrsToList (
            host: val:
            let
              port = toString (val.sshPort or 22);
            in
            if val ? tailnet then
              [
                ''
                  Host ${host}
                    HostName ${val.tailnet}
                    Port ${port}''
                ''
                  Host ${host}-lan
                    HostName ${val.ipv4}
                    Port ${port}''
              ]
            else
              [
                ''
                  Host ${host}
                    HostName ${val.ipv4}
                    Port ${port}''
              ]
          ) hostsAddr
        )
      )
      + "\n";

    # this config will be written to /etc/ssh/ssh_known_hosts
    knownHosts = {
      # https://docs.github.com/en/authentication/keeping-your-account-and-data-secure/githubs-ssh-key-fingerprints
      "github.com" = {
        hostNames = [ "github.com" ];
        publicKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIOMqqnkVzrm0SdG6UOoqKLsabgH5C9okWi0dh2l9GKJl";
      };
    }
    // lib.mapAttrs (host: val: {
      hostNames = [
        host
      ]
      ++ lib.optionals (val ? tailnet) [
        "${host}.${tailnetDomain}"
        val.tailnet
      ]
      ++ [ val.ipv4 ]
      ++ (val.extraHostNames or [ ]);
      inherit (val) publicKey;
    }) hostsAddr;
  };
}
