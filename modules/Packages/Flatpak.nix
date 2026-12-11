{ den, inputs, ... }: {

  flake-file = {
    
    inputs = {
      nix-flatpak = {
        url = "github:gmodena/nix-flatpak/?ref=latest";
      };
    };

  };

  den.aspects.flatpak = {

    nixos = { pkgs, ... }: {

      imports = [
        inputs.nix-flatpak.nixosModules.nix-flatpak
      ];

      services.flatpak = {
        enable = true;
        remotes = [{
          name = "flathub"; location = "https://dl.flathub.org/repo/flathub.flatpakrepo";
        }];
        packages = [
          "com.github.unrud.VideoDownloader"
          #"com.github.Matoking.protontricks"
          "com.github.tchx84.Flatseal"
           "one.ablaze.floorp"
          #"at.vintagestory.VintageStory"
          "com.discordapp.Discord"

          # Theme for sandboxed apps (see overrides below). GTK 3 apps load the
          # theme by name, so it has to be installed as a Flatpak extension.
          "org.gtk.Gtk3theme.adw-gtk3"
          "org.gtk.Gtk3theme.adw-gtk3-dark"
          # Kvantum for Qt apps, one per KDE runtime: Qt 6 and Qt 5
          "org.kde.KStyle.Kvantum//6.10"
          "org.kde.KStyle.Kvantum//5.15-25.08"
          #"com.valvesoftware.Steam"
          # "net.davidotek.pupgui2"    


        ];
        update.onActivation = true;

        # Make every Flatpak follow the system theme (Stylix GTK colours,
        # Kvantum for Qt, icons, cursor). They're sandboxed, so they need
        # read-only access to where those live: the config folders, and
        # /nix/store, which the themes, icons and cursor are symlinks into.
        overrides.global = {
          Context.filesystems = [
            "xdg-config/gtk-3.0:ro"   # Stylix's GTK 3 colours
            "xdg-config/gtk-4.0:ro"   # Stylix's GTK 4 / libadwaita colours
            "xdg-config/Kvantum:ro"   # Kvantum theme choice (Catppuccin Mocha)
            "/nix/store:ro"
            "xdg-data/icons:ro"
            "~/.icons:ro"
          ];
          Environment = {
            GTK_THEME = "adw-gtk3-dark";
            QT_STYLE_OVERRIDE = "kvantum";
            XCURSOR_THEME = "Bibata-Modern-Classic";
            XCURSOR_SIZE = "16";
          };
        };


      };

      # A switch that restarts NetworkManager or Pi-hole leaves DNS down for a
      # few seconds, and the install failing then fails the whole switch. Wait
      # (up to a minute) until Flathub resolves; past that, run anyway so a real
      # error still shows.
      systemd.services.flatpak-managed-install = {
        wants = [ "network-online.target" ];
        after = [ "network-online.target" ];
        serviceConfig.ExecStartPre = "${pkgs.writeShellScript "wait-for-flathub" ''
          for _ in $(seq 60); do
            ${pkgs.getent}/bin/getent hosts dl.flathub.org >/dev/null && exit 0
            sleep 1
          done
          echo "dl.flathub.org still doesn't resolve, trying anyway" >&2
        ''}";
      };


    };
  };


}
