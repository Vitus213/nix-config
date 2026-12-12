{ lib }:
rec {
  # 日常三机的地址表。`ssh <host>` 走固定的 Tailnet 地址（在家经局域网直连，出门跨网可达），
  # `ssh <host>-lan` 保留局域网地址，Tailscale 不可用时使用。
  tailnetDomain = "tailnet.samuka007.top";
  machines = {
    apollo = {
      lan = "192.168.100.4";
      tailnet = "100.64.0.17";
    };
    athena = {
      lan = "192.168.100.11";
      # WiFi 备用地址，路由器 DHCP 固定租约
      extraLan = [ "192.168.100.12" ];
      tailnet = "100.64.0.18";
    };
    artemis = {
      lan = "192.168.100.5";
      tailnet = "100.64.0.20";
    };
  };

  machineHostNames =
    host: m:
    [
      host
      "${host}.${tailnetDomain}"
      m.tailnet
      m.lan
    ]
    ++ (m.extraLan or [ ]);

  ssh = {
    # SSH host aliases for the machines in `machines`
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
          lib.mapAttrsToList (host: m: [
            ''
              Host ${host}
                HostName ${m.tailnet}
                Port 22''
            ''
              Host ${host}-lan
                HostName ${m.lan}
                Port 22''
          ]) machines
        )
      )
      + "\n"
      + ''
        Host j1900
          HostName 192.168.100.3
          Port 22
      '';

    # this config will be written to /etc/ssh/ssh_known_hosts
    knownHosts =
      let
        machine =
          host: publicKey:
          let
            m = machines.${host};
          in
          {
            inherit publicKey;
            hostNames = machineHostNames host m;
          };
      in
      {
        # https://docs.github.com/en/authentication/keeping-your-account-and-data-secure/githubs-ssh-key-fingerprints
        "github.com".publicKey =
          "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIOMqqnkVzrm0SdG6UOoqKLsabgH5C9okWi0dh2l9GKJl";
        apollo = machine "apollo" "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIEMXO6/x1DtOnitqseH1jc34Nf489GCBFAgPAHyoWS7U";
        athena = machine "athena" "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIPl9yGPLm/Oacc/MiteQswtAgYJI015TtbE0LAP9Chof";
        artemis = machine "artemis" "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIPno/uSP9Aubo1zCQlZWDq2lif2MGHOTuY0fDnwv9AFY";
        "j1900" = {
          hostNames = [
            "j1900"
            "192.168.100.3"
          ];
          publicKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIE9QWImV7ez61ubrDDzhyG9y4AlCl8KYXd2TOWX9iync";
        };
      };
  };
}
