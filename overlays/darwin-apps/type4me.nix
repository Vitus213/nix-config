{
  lib,
  stdenvNoCC,
  fetchurl,
  _7zz,
}:
stdenvNoCC.mkDerivation (finalAttrs: {
  pname = "type4me";
  version = "2.8.0";

  src = fetchurl {
    url = "https://github.com/joewongjc/type4me/releases/download/v${finalAttrs.version}/Type4Me-v${finalAttrs.version}-cloud.dmg";
    sha256 = "54a947c9951d09438874e4df38fc45a565ad33a89e496703a51907ff17615e33";
  };

  # DMG 是 APFS 格式，由 7-Zip 解包，无需挂载。
  nativeBuildInputs = [ _7zz ];
  sourceRoot = "Type4Me.app";
  dontPatch = true;
  dontConfigure = true;
  dontBuild = true;
  # 保留上游签名与录音、辅助功能权限对应的应用身份。
  dontFixup = true;

  installPhase = ''
    runHook preInstall
    mkdir -p "$out/Applications/Type4Me.app"
    cp -R . "$out/Applications/Type4Me.app"
    runHook postInstall
  '';

  meta = {
    description = "Type4Me cloud speech input for macOS";
    homepage = "https://github.com/joewongjc/type4me";
    license = lib.licenses.mit;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    platforms = lib.platforms.darwin;
  };
})
