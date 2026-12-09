{den, lib, ...}:
{
  den.aspects.fluorine = {

    nixos = {pkgs, ...}: {
      services.envfs.enable = true;
      programs.fuse.userAllowOther = true;

      programs.nix-ld.enable = true;
      programs.nix-ld.libraries = with pkgs; [
        libGL
        libGLX
        libxcb
        nspr
        nss
        libgbm
        fontconfig
        libX11
        libxkbcommon
        stdenv.cc.cc.lib # libstdc++
        wayland
        dotnet-runtime_10
        libgpg-error
      ];

      # nxm/modl links go to the handler entry defined under homeManager below.
      # Set system-wide like the browser defaults, so Home Manager doesn't have
      # to take over ~/.config/mimeapps.list.
      xdg.mime.defaultApplications = {
        "x-scheme-handler/nxm" = "fluorine-nxm-handler.desktop";
        "x-scheme-handler/modl" = "fluorine-nxm-handler.desktop";
      };

    };
 
    homeManager = {config, ...}: {
      
      xdg.desktopEntries.fluorine-nxm-handler = {
        name = "Fluorine Manager NXM Handler";
        exec = "${config.home.homeDirectory}/.local/bin/mo2-nxm-handler %u";
        mimeType= [ "x-scheme-handler/nxm" "x-scheme-handler/modl" ];
        noDisplay = true;
      };

    };


  };
}
