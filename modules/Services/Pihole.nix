{ inputs, self, den, ... }:

{
  den.aspects.pihole = {
    nixos = {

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
      systemd.services.pihole-ftl.serviceConfig.EnvironmentFile = "-/etc/pihole/web-password.env";

      networking.nameservers = [ "127.0.0.1" "::1" ];
      networking.networkmanager.dns = "none";

    };

  };
}
