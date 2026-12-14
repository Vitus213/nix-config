{
  system,
  specialArgs,
  mkHome,
}:
let
  inherit (specialArgs)
    nix-darwin
    nixpkgs-darwin
    home-manager
    self
    ;
in
{
  darwinConfigurations.artemis = nix-darwin.lib.darwinSystem {
    inherit system specialArgs;
    modules = [
      ../../secrets/darwin.nix
      ../../modules/darwin
      ../../hosts/darwin-artemis
      {
        modules.desktop.fonts.enable = true;
        system.configurationRevision = self.rev or null;
        nixpkgs.pkgs = import nixpkgs-darwin {
          inherit system;
          config.allowUnfree = true;
        };
      }
      home-manager.darwinModules.home-manager
      (mkHome [
        ../../hosts/darwin-artemis/home.nix
        ../../home/darwin
      ])
    ];
  };
}
