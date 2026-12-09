{ lib, den, pkgs, ... }:
{
  # enable hm by default
  den.schema.user.classes = lib.mkDefault [ "homeManager" ];

  den.default = {

    nixos.system.stateVersion = "26.05";
    homeManager.home.stateVersion = "26.05";

    includes = [
      den.provides.define-user
      den.provides.hostname
      den.provides.inputs'
      den.provides.self'
      den.aspects.fonts
      den.aspects.os-rebuild
    ];




    nixos = {

      fileSystems."/boot" =
        { device = "/dev/disk/by-uuid/2C02-C14E";
        fsType = "vfat";
        options = [ "fmask=0077" "dmask=0077" ];
        };


              boot.loader = {
                efi.canTouchEfiVariables = true;
                grub = {
                  #theme = "${pkgs.kdePackages.breeze-grub}/grub/themes/breeze";
                  enable = true;
                  useOSProber = true;
                  efiSupport = true;
                  devices = ["nodev"];
                };
              };
    };
  };
}
