_: final: prev:
prev.lib.optionalAttrs prev.stdenv.hostPlatform.isDarwin {
  # QQ 走腾讯官方签名接口，来源、版本和 SHA-256 固定在包定义里。
  qq = final.callPackage ./qq.nix { };
  neteasemusic = final.callPackage ./neteasemusic.nix { };
  type4me = final.callPackage ./type4me.nix { };
}
