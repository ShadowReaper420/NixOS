{ lib, den, pkgs, inputs, ... }:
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
      # pkgs.stable.<name> installs a package from the stable release
      # (nixpkgs-stable in dendritic.nix) instead of unstable, e.g.
      #   environment.systemPackages = [ pkgs.stable.blender ];
      # It shares this system's nixpkgs settings, so unfree rules still apply.
      nixpkgs.overlays = [
        (final: prev: {
          stable = import inputs.nixpkgs-stable {
            inherit (prev.stdenv.hostPlatform) system;
            inherit (prev) config;
          };
        })
      ];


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
