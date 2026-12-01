{
  # NOTE: haumea 只把签名里显式命名的参数从 args 中传入，`@args` 再整体透传给
  # mylib.nixosSystem（其内部使用 system / genSpecialArgs / inputs / myvars 等）。
  # 因此这些参数即使本文件没有直接使用，也必须保留在签名里。
  inputs,
  lib,
  myvars,
  mylib,
  system,
  genSpecialArgs,
  ...
}@args:
let
  name = "generic";
  desktop = import ../../../hosts/_shared/desktop.nix;
  modules = {
    nixos-modules = desktop.nixos-modules ++ [
      (mylib.relativeToRoot "hosts/olympians-${name}")
      {
        image.modules.iso.isoImage = {
          makeEfiBootable = true;
          makeUsbBootable = true;
        };
      }
    ];
    home-modules = desktop.home-modules ++ [
      (mylib.relativeToRoot "hosts/olympians-${name}/home.nix")
    ];
  };
in
{
  nixosConfigurations = {
    "${name}" = mylib.nixosSystem (modules // args);
  };

  # generate iso image for hosts with desktop environment
  packages = {
    "${name}" = inputs.self.nixosConfigurations."${name}".config.system.build.images.iso;
  };
}
