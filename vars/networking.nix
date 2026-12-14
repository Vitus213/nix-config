{ lib }:
rec {
  # 局域网主机单一事实来源：驱动 /etc/ssh/ssh_config、known_hosts 及用户 SSH/备份配置。
  hostsAddr = {
    apollo = {
      ipv4 = "192.168.100.4";
      publicKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIEMXO6/x1DtOnitqseH1jc34Nf489GCBFAgPAHyoWS7U";
    };
    artemis = {
      ipv4 = "192.168.100.5";
      publicKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIPno/uSP9Aubo1zCQlZWDq2lif2MGHOTuY0fDnwv9AFY";
    };
    athena = {
      ipv4 = "192.168.100.11";
      extraHostNames = [ "192.168.100.12" ];
      publicKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIPl9yGPLm/Oacc/MiteQswtAgYJI015TtbE0LAP9Chof";
    };
    j1900 = {
      ipv4 = "192.168.100.3";
      publicKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIE9QWImV7ez61ubrDDzhyG9y4AlCl8KYXd2TOWX9iync";
    };
  };

  ssh = {
    # SSH host aliases for the machines in hostsAddr
    # this config will be written to /etc/ssh/ssh_config
    #
    # Config format:
    #   Host —  given the pattern used to match against the host name given on the command line.
    #   HostName — specify nickname or abbreviation for host
    #   IdentityFile — the location of your SSH key authentication file for the account.
    # Format in details:
    #   https://www.ssh.com/academy/ssh/config
    extraConfig = lib.concatStrings (
      lib.mapAttrsToList (host: val: ''
        Host ${host}
          HostName ${val.ipv4}
          Port ${toString (val.sshPort or 22)}
      '') hostsAddr
    );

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
        val.ipv4
      ]
      ++ (val.extraHostNames or [ ]);
      inherit (val) publicKey;
    }) hostsAddr;
  };
}
