{ lib, ... }:
{
  # Network discovery on a local network, mDNS
  # With this enabled, you can access your machine at <hostname>.local
  # https://avahi.org/
  services.avahi = {
    enable = true;
    nssmdns4 = true;
    settings.publish = {
      disable-publishing = false;
      publish-domain = true;
      disable-user-service-publishing = false;
      publish-addresses = true;
    };
  };

  networking = {
    # Disable the firewall by default; allowedTCPPorts is kept ready for hosts that enable it.
    firewall = {
      enable = lib.mkDefault false;
      allowedTCPPorts = [
        # localsend
        53317

        # tcp ports for testing & sharing
        63080
        63081
        63082
        63083
        63084
        63085
        63086
        63087
        63088
        63089
      ];
    };

    # Use NTP servers located in mainland China to synchronize the system time
    timeServers = [
      "ntp.aliyun.com" # Aliyun NTP Server
      "ntp.tencent.com" # Tencent NTP Server
    ];
  };

  # dynamically update /etc/hosts for testing
  # Note that changes made in this way will be discarded when switching configurations.
  environment.etc.hosts.mode = "0644";
}
