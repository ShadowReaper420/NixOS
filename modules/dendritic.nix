{ inputs, pkgs, config, ... }:
{
  imports = [
    (inputs.flake-file.flakeModules.dendritic or { })
    (inputs.den.flakeModules.dendritic or { })
  ];

  # other inputs may be defined at a module using them.
  flake-file = {

    inputs = {
      nixpkgs.url = "nixpkgs/nixos-unstable";
      # Stable packages, as pkgs.stable.<name> (see defaults.nix)
      nixpkgs-stable.url = "github:NixOS/nixpkgs/nixos-26.11";

      den.url = "github:denful/den";
      flake-file.url = "github:vic/flake-file";
      home-manager = {
        url = "github:nix-community/home-manager";
        inputs.nixpkgs.follows = "nixpkgs";
      };

    };
  };
}
