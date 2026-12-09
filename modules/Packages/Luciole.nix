{den, inputs, ...}:
{

  flake-file = {

    inputs = {

      luciole.url = "github:noctalia-dev/luciole";
    };
  };

  den.aspects.luciole = {

    nixos = {pkgs, ...}: {

      imports = [ inputs.luciole.nixosModules.default ];

      programs.luciole.enable = true;
      services.gvfs.enable = true;
    };

    homeManager = { config, ... }:
    let
      c = config.lib.stylix.colors;
    in
    {
      xdg.configFile."luciole/colors.toml".text = ''
        [colors]
        primary = "#${c.base0D}"
        on_primary = "#${c.base00}"
        primary_container = "#${c.base02}"
        on_primary_container = "#${c.base0D}"
        secondary = "#${c.base0E}"
        on_secondary = "#${c.base00}"
        secondary_container = "#${c.base02}"
        on_secondary_container = "#${c.base0E}"
        tertiary = "#${c.base0C}"
        on_tertiary = "#${c.base00}"
        tertiary_container = "#${c.base02}"
        on_tertiary_container = "#${c.base0C}"
        error = "#${c.base08}"
        on_error = "#${c.base00}"
        error_container = "#${c.base02}"
        on_error_container = "#${c.base08}"
        surface = "#${c.base00}"
        on_surface = "#${c.base05}"
        on_surface_variant = "#${c.base04}"
        surface_container_low = "#${c.base01}"
        surface_container = "#${c.base02}"
        surface_container_high = "#${c.base02}"
        surface_container_highest = "#${c.base03}"
        outline_variant = "#${c.base03}"
        shadow = "#${c.base01}"
        scrim = "#000000"
        hover = "#${c.base0C}"
        on_hover = "#${c.base00}"
      '';
    };
  };
}
