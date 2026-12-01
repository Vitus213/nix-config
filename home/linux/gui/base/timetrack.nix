{
  tailctl,
  ...
}:
{
  # tailctl：niri 事件流采集（窗口 + AFK）写入 ActivityWatch，终端 htop 风格看板。
  # 采集器是用户服务，随 niri.service 启停；aw-server-rust 由同一模块一并启用。
  imports = [ tailctl.homeManagerModules.default ];

  services.tailctl.enable = true;
}
