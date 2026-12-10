{ inputs, self, den, ... }:

{
  den.aspects.pihole = {
    nixos = { lib, pkgs, ... }: {

      services.pihole-ftl = {
        enable = true;
        queryLogDeleter.enable = true;

        settings.dns = {
          upstreams = [ "9.9.9.9" "149.112.112.112" "2620:fe::fe" "2620:fe::9" ];
          listeningMode = "LOCAL";
        };

        lists = [
          {
            url = "https://raw.githubusercontent.com/StevenBlack/hosts/master/hosts";
            type = "block";
            enabled = true;
            description = "StevenBlack unified hosts";
          }
          {
            url = "https://raw.githubusercontent.com/hagezi/dns-blocklists/main/adblock/pro.txt";
            type = "block";
            enabled = true;
            description = "hagezi blocklist";
          }
        ];
      };

      services.pihole-web = {
        enable = true;
        ports = [ "443s" ];
      };

      # The NixOS module keeps pihole.toml read-only, so `pihole setpassword`
      # can't save a password. FTL reads FTLCONF_<setting> environment
      # variables instead; this file holds
      #   FTLCONF_webserver_api_password=<password>
      # and lives only on this machine (root-only), not in the repo.
      # The "-" means Pi-hole still starts if the file doesn't exist.
      systemd.services.pihole-ftl = {
        serviceConfig = {
          # The password: from sops once it is set up (Sops.nix adds that file),
          # otherwise this root-only file. The "-" means it may be missing.
          EnvironmentFile = [ "-/etc/pihole/web-password.env" ];
          # This PC uses only Pi-hole for DNS, so it must not stay down. The
          # module restarts it only on a crash, 1s apart, and systemd gives up
          # after 5 tries in 10s, which a resume from suspend can hit while the
          # network comes back. Keep retrying, a little slower, with no limit.
          Restart = lib.mkForce "always";
          RestartSec = lib.mkForce 3;
        };
        unitConfig.StartLimitIntervalSec = 0;
      };

      # Start fresh after waking from suspend or hibernate.
      powerManagement.resumeCommands = "${pkgs.systemd}/bin/systemctl --no-block restart pihole-ftl.service";

      networking.nameservers = [ "127.0.0.1" "::1" ];
      networking.networkmanager.dns = "none";

    };

  };
}
