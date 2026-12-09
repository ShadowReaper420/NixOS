{  den, inputs, ... }:

{
  den.aspects.utils = {

    includes = [
      (den.batteries.unfree [ "7zz" "p7zip" "obsidian" "discord" "discord-unwrapped" "discord-canary" "discord-canary-unwrapped" "lsfg-vk" ])
    ];

    nixos = {pkgs, lib, ...}: {


     # programs.nix-index-database.comma.enable = true;
      programs.nix-ld.enable = true;
      nix.nixPath = [ "nixpkgs=${inputs.nixpkgs}" ];

      environment.systemPackages = 
      (with pkgs; [
        wget
        dotnet-runtime
        #nexusmods-app-unfree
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
        discord
        godot
        brave
        themechanger
        kdePackages.qtstyleplugin-kvantum
        kicad
        #davinci-resolve
        obs-studio
        blender
        #krita
        gimp
        #brave  
        kdePackages.kwalletmanager
        
        kdePackages.qtbase
        kdePackages.qttools
        kdePackages.qtdeclarative
        kdePackages.qtquick3d  
        kdePackages.qtscxml
        #kdePackages.qt6gtk2
        desmume
        r2modman
        wireplumber
        kdePackages.partitionmanager
        kdePackages.qt6ct
        planify
        winboat
        ollama
        gocryptfs

      ]
      ++
      [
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
        emacs
        ripgrep
        #cargo
        alejandra
        docker-compose
        godot
        lua-language-server
        ispell
        fd
        gvfs
        gradle_9 
        jdk25
        
        maven
        (gradle.override {javaToolchains = [jdk25];})
        tuios
        helix
        

      ]
      ++
      [
        #CLI Collection
        zoxide
        fzf
        fastfetch
        ranger
        btop
        lazygit
        television
      ]
      ++
      [
        #quickshell shite
        #wallust
        #quickshell
        kdePackages.qt5compat
        kdePackages.qtmultimedia
        kdePackages.qtsvg
        kdePackages.qtimageformats
      ])
      ++
      (with pkgs; [
        prismlauncher
        # Dropped from nixpkgs on 2026-11-27, so it's packaged in ./_floorp
        (wrapFirefox (callPackage ./_floorp/package.nix { }) { pname = "floorp-bin"; })
        lazygit
        libreoffice
        mpv
        keepassxc
        kdePackages.gwenview
        kdePackages.kate
        obsidian
        thunderbird
        kdePackages.ktorrent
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
