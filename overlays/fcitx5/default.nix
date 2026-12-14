# 仅为 Fcitx 选择雾凇数据，其他 Rime 消费者保留上游默认值。
_: _: prev:
prev.lib.optionalAttrs prev.stdenv.hostPlatform.isLinux {
  fcitx5-rime = prev.fcitx5-rime.override { rimeDataPkgs = [ prev.rime-ice ]; };
}
