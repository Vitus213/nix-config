{ lib, ... }:
{
  boot.loader = {
    grub.enable = lib.mkDefault false;
    efi = {
      canTouchEfiVariables = lib.mkDefault true;
      efiSysMountPoint = lib.mkDefault "/boot";
    };
    systemd-boot = {
      # we use Git for version control, so we don't need to keep too many generations.
      configurationLimit = lib.mkDefault 10;
      # pick the highest resolution for systemd-boot's console.
      consoleMode = lib.mkDefault "max";
    };
    timeout = lib.mkDefault 10; # wait for x seconds to select the boot entry
  };
}
