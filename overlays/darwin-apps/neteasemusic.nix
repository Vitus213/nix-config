{
  lib,
  stdenvNoCC,
  fetchurl,
  _7zz,
}:
stdenvNoCC.mkDerivation (finalAttrs: {
  pname = "neteasemusic";
  version = "3.1.14.3459";

  # 官方 CDN 只响应带浏览器标识和来源页的请求。
  # 包体已验证为 Hangzhou Netease Cloud Music Technology 的 Developer ID 签名并通过苹果公证。
  src = fetchurl {
    url = "https://d1.music.126.net/dmusic/NeteaseCloudMusic_Music_official_${finalAttrs.version}_arm64.dmg";
    sha256 = "fb4c990c7c92451600945441c9a8ecd8b456427b33f93000f5fb21e6fc7d4df5";
    curlOptsList = [
      "--user-agent"
      "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.4 Safari/605.1.15"
      "--referer"
      "https://music.163.com/"
    ];
  };

  nativeBuildInputs = [ _7zz ];
  sourceRoot = "app/网易云音乐/NeteaseMusic.app";
  dontPatch = true;
  dontConfigure = true;
  dontBuild = true;
  # 保留上游 Developer ID 签名与公证。
  dontFixup = true;

  # 该映像的 HFS+ 卷头声明的大小大于分区数据，7-Zip 一步解包会报归档不完整。
  # 先只导出外层分区，把 HFS+ 分区补零到卷头声明的大小，再单独解文件层。
  unpackPhase = ''
    runHook preUnpack
    7zz x -y -tDmg -bso0 -bsp0 "$src" -oinner
    img=(inner/4.disk*)
    # HFS+ 卷头位于分区偏移 1024 处，blockSize 和 totalBlocks 分别在其后第 40、44 字节。
    blockSize=$((16#$(od -An -j1064 -N4 -tx1 "''${img[0]}" | tr -d ' \n')))
    totalBlocks=$((16#$(od -An -j1068 -N4 -tx1 "''${img[0]}" | tr -d ' \n')))
    truncate -s $((blockSize * totalBlocks)) "''${img[0]}"
    7zz x -y -tHFS -bso0 -bsp0 "''${img[0]}" -oapp
    runHook postUnpack
  '';

  installPhase = ''
    runHook preInstall
    mkdir -p "$out/Applications/NeteaseMusic.app"
    cp -R . "$out/Applications/NeteaseMusic.app"
    runHook postInstall
  '';

  meta = {
    description = "NetEase Cloud Music for macOS";
    homepage = "https://music.163.com/";
    license = lib.licenses.unfree;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    platforms = [ "aarch64-darwin" ];
  };
})
