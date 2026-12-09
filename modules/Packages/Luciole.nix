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
  };
}
