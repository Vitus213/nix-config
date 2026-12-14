{
  nixpak,
  ...
}:
{
  # Add nixpaked Apps into nixpkgs, and reference them in home-manager or other nixos modules
  nixpkgs.overlays = [
    (final: prev: {
      nixpaks = {
        telegram-desktop = prev.callPackage ./telegram-desktop.nix {
          mkNixPak = nixpak.lib.nixpak {
            inherit (final) lib;
            pkgs = final;
          };
        };
      };
    })
  ];
}
