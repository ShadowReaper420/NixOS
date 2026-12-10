{
  den,
  inputs,
  ...
}: {
  den.aspects.utils = {
    includes = [
      (den.batteries.unfree ["7zz" "p7zip" "obsidian" "lsfg-vk"])
    ];

    nixos = {
      pkgs,
      lib,
      ...
    }: {
      # programs.nix-index-database.comma.enable = true;
      programs.nix-ld.enable = true;
      nix.nixPath = ["nixpkgs=${inputs.nixpkgs}"];

      environment.systemPackages =
        (with pkgs;
          [
            wget
            kitty
            fuse
            kdePackages.ark
            unrar
            kdePackages.kservice
            kdePackages.ktorrent
            cpio
            libadwaita
            zenity
            p7zip-rar
            #vesktop
            godot
            themechanger
            kdePackages.qtstyleplugin-kvantum
            #davinci-resolve
            obs-studio
            blender
            #krita
            kdePackages.kwalletmanager
            kdePackages.qtbase
            kdePackages.qttools
            kdePackages.qtdeclarative
            kdePackages.qtquick3d
            kdePackages.qtscxml
            #kdePackages.qt6gtk2
            desmume
            #r2modman
            wireplumber
            kdePackages.partitionmanager
            kdePackages.qt6ct
          ]
          ++ [
            #lsp and other Dev crap
            git
            visualvm
            nixd
            dotnet-runtime_10
            gh
            nodejs
            #python315
            #nil
            cmake
            clang
            #rust-analyzer
            #rustc
            #python313Packages.python-lsp-server
            ripgrep
            #cargo
            alejandra
            docker-compose
            lua-language-server
            ispell
            fd
            gvfs
            jdk25

            maven
            (gradle.override {javaToolchains = [jdk25];})
            tuios
            helix
          ]
          ++ [
            #CLI Collection
            zoxide
            fzf
            fastfetch
            ranger
            btop
            lazygit
            television
          ]
          ++ [
            #quickshell shite
            #wallust
            #quickshell
            kdePackages.qt5compat
            kdePackages.qtmultimedia
            kdePackages.qtsvg
            kdePackages.qtimageformats
          ])
        ++ (with pkgs; [
          libreoffice
          mpv
          keepassxc
          kdePackages.gwenview
          kdePackages.kate
          obsidian
          thunderbird
          #discord-canary
          #quantframe
        ]);

      programs.thunar = {
        enable = false;
        plugins = with pkgs; [
          thunar-archive-plugin
        ];
      };

      services.tumbler.enable = true;
      services.gvfs.enable = true;
    };
  };
}
