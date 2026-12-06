{
  lib,
  stdenvNoCC,
  runCommandLocal,
  _7zz,
  curl,
  jq,
  cacert,
}:
let
  # 官方下载地址带时效签名，不带签名会 403：先向腾讯签名接口换取临时地址，再按固定 SHA-256 校验。
  # 包体已验证为 Tencent Technology (Shanghai) 的 Developer ID 签名并通过苹果公证。
  version = "7.0.5-2026-12-02";
  url = "https://qqdl.gtimg.cn/qqfile/QQNTV2/9.9.38/release/618e80d9/QQ_7.0.5_261202_01.dmg";
  src =
    runCommandLocal "QQ_7.0.5_261202_01.dmg"
      {
        outputHash = "sha256-0u0I8kiNPwyIQbcaD7B6jp4t5dVkTpTJuICRbBjja2U=";
        outputHashMode = "flat";
        nativeBuildInputs = [
          curl
          jq
          cacert
        ];
      }
      ''
        signedUrl=$(
          curl -fsS --retry 3 -X POST "https://im.qq.com/http2rpc/gotrpc/noauth/trpc.qqntv2.urlsign.UrlSign/GetSign" \
            -H "Content-Type: application/json" \
            -H 'x-oidb: {"uint32_command":"0x9b8e","uint32_service_type":1}' \
            -d "{\"url\":\"${url}\"}" | jq -er '.data.url'
        )
        curl -fL --retry 3 -o "$out" "$signedUrl"
      '';
in
stdenvNoCC.mkDerivation {
  pname = "qq";
  inherit version src;

  # DMG 由 7-Zip 解包，同时支持 HFS+ 与 APFS，无需挂载。
  nativeBuildInputs = [ _7zz ];
  sourceRoot = "QQ";
  dontPatch = true;
  dontConfigure = true;
  dontBuild = true;
  # 保留上游 Developer ID 签名与公证。
  dontFixup = true;

  installPhase = ''
    runHook preInstall
    mkdir -p "$out/Applications"
    cp -a QQ.app "$out/Applications"
    runHook postInstall
  '';

  meta = {
    description = "QQ for macOS";
    homepage = "https://im.qq.com/";
    license = lib.licenses.unfree;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    platforms = [
      "aarch64-darwin"
      "x86_64-darwin"
    ];
  };
}
