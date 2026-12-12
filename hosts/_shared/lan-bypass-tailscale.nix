# J1900 向 Tailnet 宣告 192.168.100.0/24 后，Linux 接受的子网路由位于 table 52，其 ip rule（5270）
# 优先于 main（32766）。常驻在该局域网的 apollo、athena 若不绕行，发往网关 192.168.100.253 的流量
# 会先经 Tailscale 绕到 J1900 再回来。按 Tailscale 官方做法，在它的规则之前把该网段指回 main；
# main 里没有该网段路由时（不在家）继续落到后面的规则。
# https://tailscale.com/docs/reference/troubleshooting/network-configuration/lan-traffic-overlapping-subnets
{
  lib,
  pkgs,
  ...
}:
{
  systemd.services.lan-bypass-tailscale = {
    description = "Keep 192.168.100.0/24 on LAN routes, ahead of Tailscale's ip rules";
    after = [ "network.target" ];
    wantedBy = [ "multi-user.target" ];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
    };
    script = ''
      if ! ${pkgs.iproute2}/bin/ip rule show | grep -q "to 192.168.100.0/24 lookup main"; then
        ${pkgs.iproute2}/bin/ip rule add to 192.168.100.0/24 priority 2500 lookup main
      fi
    '';
  };
}
