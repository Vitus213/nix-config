{
  lib,
  config,
  pkgs,
  agenix,
  mysecrets,
  myvars,
  ...
}:
with lib;
let
  cfg = config.modules.secrets;

  catalog = import ./catalog.nix { inherit lib mysecrets; };
in
{
  imports = [
    agenix.nixosModules.default
  ];

  options.modules.secrets = {
    desktop.enable = mkEnableOption "NixOS Secrets for Desktops";

    preservation.enable = mkEnableOption "whether use preservation and ephemeral root file system";
  };

  config = mkIf cfg.desktop.enable {
    environment.systemPackages = [
      agenix.packages."${pkgs.stdenv.hostPlatform.system}".default
    ];

    # if you changed this key, you need to regenerate all encrypt files from the decrypt contents!
    age.identityPaths =
      if cfg.preservation.enable then
        [
          "/persistent/home/${myvars.username}/.ssh/id_ed25519"
        ]
      else
        [
          "/home/${myvars.username}/.ssh/id_ed25519"
        ];

    nix.extraOptions = ''
      !include /etc/agenix/nix-access-tokens
    '';

    age.secrets = catalog.userSecrets {
      owner = myvars.username;
      nixos = true;
    };

    system.activationScripts = mkIf cfg.preservation.enable {
      retirePersistedAgenix = {
        deps = [ "agenix" ];
        text = ''
          if ${pkgs.util-linux}/bin/mountpoint -q /etc/agenix; then
            if [ ! /etc/agenix -ef /persistent/etc/agenix ]; then
              echo "Refusing to unmount unknown /etc/agenix source" >&2
              exit 1
            fi
            # Retain historical copies at /persistent/etc/agenix; never remove data.
            ${pkgs.util-linux}/bin/umount /etc/agenix || exit 1
          fi
        '';
      };
      etc.deps = [ "retirePersistedAgenix" ];
    };

    # Keep consumer paths stable; plaintext lives only in agenix's runtime filesystem.
    environment.etc = builtins.listToAttrs (
      map (
        name: nameValuePair "agenix/${name}" { source = config.age.secrets.${name}.path; }
      ) catalog.etcLinks
    );
  };
}
