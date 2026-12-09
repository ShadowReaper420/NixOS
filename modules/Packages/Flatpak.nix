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
        #  "com.discordapp.Discord"
          #"com.valvesoftware.Steam"
          # "net.davidotek.pupgui2"    


        ];
        update.onActivation = true;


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
