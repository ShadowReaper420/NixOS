{den, ...}: {
  den.aspects.flugel = {
    includes = [
      den.aspects.nushell
      den.batteries.define-user
      den.batteries.primary-user
      (den.batteries.user-shell "nushell")
      den.aspects.stylix
      # den.aspects.niri
      den.aspects.hyprland
      den.aspects.dolphin
      den.aspects.fluorine
      den.aspects.pihole
      den.aspects.sops
      den.aspects.distrobox
      den.aspects.gaming
      den.aspects.utils
      den.aspects.emacs
      den.aspects.os-rebuild
      den.aspects.spotify
      den.aspects.flatpak
      #den.aspects.nolvus-dashboard
      den.aspects.scarletnx
      #den.aspects.tennoscope
      den.aspects.luciole
    ];
    user = {
      initialPassword = "1234";

      extraGroups = [
        "wheel"
        "disk"
        "networkmanager"
        "fuse"
      ];
    };

    nixos = {config, ...}: {
      #programs.fish.enable = true;
    };
  };
}
