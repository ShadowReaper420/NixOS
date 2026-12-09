{

  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs?ref=nixos-unstable";
    flake-parts.url = "github:hercules-ci/flake-parts";
  };


  outputs = inputs @ {flake-parts, ...}:

  flake-parts.lib.mkFlake {inherit inputs;}
  {
    systems = ["x86_64-linux"];
    perSystem = { pkgs, ... }:
      {

      devShells.default = with pkgs; mkShell {

        nativeBuildInputs = [
         pkg-config
        ];

        buildInputs =
          [];
      };
    };
  };

}

