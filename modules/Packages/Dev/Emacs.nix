{den, inputs, ... }:
{
  flake-file.inputs.nix-doom-emacs-unstraightened = {
    url = "github:marienz/nix-doom-emacs-unstraightened";
    inputs.nixpkgs.follows = "";
  };

  den.aspects.emacs = {
    nixos = {pkgs, ...}:
    let
      doomEmacs = (inputs.nix-doom-emacs-unstraightened.lib.doomFromPackages pkgs {
        doomDir = ./_doom;
        doomLocalDir = "~/.local/share/nix-doom";
        extraPackages = epkgs: [ epkgs.treesit-grammars.with-all-grammars ];
        extraBinPackages = with pkgs; [ git ripgrep fd lazygit nixd alejandra ];
      }).emacsWithDoom;
    in
    {

      services.emacs = {
        enable = true;
        package = doomEmacs;

      };

      environment.systemPackages = with pkgs; [
        #libtool
        #libvterm
        #nodejs_25
        nixd
        nodejs
        #python315
        #nil
        cmake
        clang
        #rust-analyzer
        #rustc
        #python313Packages.python-lsp-server
        doomEmacs
        ripgrep
        #cargo
        alejandra
        docker-compose
        godot
        lua-language-server
        ispell
        fd
        gvfs
        rust-analyzer
      ];

      programs.direnv = {
        enable = true;
      };


    };

  };
}
