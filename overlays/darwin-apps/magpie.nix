{
  lib,
  stdenvNoCC,
  fetchurl,
  unzip,
}:
stdenvNoCC.mkDerivation (finalAttrs: {
  pname = "magpie-desktop";
  version = "0.1.5458";

  src = fetchurl {
    url = "https://github.com/yetone/magpie-releases/releases/download/v${finalAttrs.version}/magpie-darwin-arm64.zip";
    sha256 = "41d2c550b8c298c6a9e867065e4ccc146a062f51c1a371ee7d114f90fa75ba94";
  };

  # 官方 zip 内直接是已签名、已公证的 magpie.app。
  nativeBuildInputs = [ unzip ];
  sourceRoot = "magpie.app";
  dontPatch = true;
  dontConfigure = true;
  dontBuild = true;
  # 保留上游签名。
  dontFixup = true;

  installPhase = ''
    runHook preInstall
    mkdir -p "$out/Applications/magpie.app"
    cp -R . "$out/Applications/magpie.app"
    runHook postInstall
  '';

  meta = {
    description = "Magpie desktop app for macOS";
    homepage = "https://github.com/yetone/magpie";
    license = lib.licenses.mit;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    platforms = [ "aarch64-darwin" ];
  };
})
