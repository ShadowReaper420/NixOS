{ inputs, den, ... }:
let
  # Secrets switch on once secrets/secrets.yaml exists (and is git-tracked);
  # until then this aspect only installs the tools. Setup steps: secrets/README.md
  secretsFile = ../../secrets/secrets.yaml;
  hasSecrets = builtins.pathExists secretsFile;
in
{
  flake-file.inputs.sops-nix = {
    url = "github:Mic92/sops-nix";
    inputs.nixpkgs.follows = "nixpkgs";
  };

  den.aspects.sops = {
    nixos = { config, lib, pkgs, ... }: {
      imports = [ inputs.sops-nix.nixosModules.sops ];

      environment.systemPackages = with pkgs; [ sops age ssh-to-age ];

      # ~/.ssh has to exist, owned by you, before the key is linked into it
      systemd.tmpfiles.rules = [ "d /home/flugel/.ssh 0700 flugel users -" ];

      sops = lib.mkIf hasSecrets {
        defaultSopsFile = secretsFile;
        # The machine decrypts at boot with its SSH host key (root-only, no
        # passphrase). You edit with your password-protected age key instead.
        age.sshKeyPaths = [ "/etc/ssh/ssh_host_ed25519_key" ];
        age.keyFile = null;
        gnupg.sshKeyPaths = [ ];

        secrets."ssh/id_ed25519" = {
          owner = "flugel";
          mode = "0600";
          path = "/home/flugel/.ssh/id_ed25519";
        };

        secrets."pihole/web-password" = lib.mkIf config.services.pihole-ftl.enable {
          restartUnits = [ "pihole-ftl.service" ];
        };
        templates."pihole-web.env" = lib.mkIf config.services.pihole-ftl.enable {
          content = "FTLCONF_webserver_api_password=${config.sops.placeholder."pihole/web-password"}\n";
          restartUnits = [ "pihole-ftl.service" ];
        };
      };

      systemd.services.pihole-ftl.serviceConfig.EnvironmentFile =
        lib.mkIf (hasSecrets && config.services.pihole-ftl.enable)
          (lib.mkAfter [ config.sops.templates."pihole-web.env".path ]);  # last one wins
    };
  };
}
