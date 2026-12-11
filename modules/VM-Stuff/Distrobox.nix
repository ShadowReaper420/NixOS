{ den, ... }:
{
  # Distrobox containers declared in Nix. Each one is created, kept in line
  # with its package list and exports, and removed when it's dropped from the
  # config, by the distrobox-sync user service (distrobox-sync.sh), which runs
  # in the background after every rebuild (and only then).
  #
  #   distroboxes.<name> = {
  #     distro   = "arch";            # arch | debian | fedora (package manager)
  #     image    = "...";             # defaults to the distro's toolbox image
  #     packages = [ "htop" ];        # from the distro's repos
  #     aur      = [ "paru-bin" ];    # Arch only, installed with yay
  #     apps     = [ "htop" ];        # desktop apps to show in your launcher
  #     bins     = [ "rg" ];          # commands to put on your PATH (~/.local/bin)
  #     init     = [ "..." ];         # shell commands run each time it starts
  #   };
  #
  # On a change it updates the container in place; if that fails, it rebuilds
  # it from scratch (your home folder is shared, so that's kept either way).
  # A new image always rebuilds. Progress: journalctl --user -u distrobox-sync -f

  den.aspects.distrobox = {

    nixos = { pkgs, ... }: {
      virtualisation.podman.enable = true;   # rootless, distrobox's default engine
      environment.systemPackages = [ pkgs.distrobox ];
    };

    homeManager = { config, lib, pkgs, ... }:
    let
      inherit (lib) mkOption types;

      defaultImage = {
        arch = "quay.io/toolbx/arch-toolbox:latest";
        debian = "quay.io/toolbx-images/debian-toolbox:latest";
        fedora = "registry.fedoraproject.org/fedora-toolbox:latest";
      };

      container = types.submodule ({ config, ... }: {
        options = {
          distro = mkOption {
            type = types.enum [ "arch" "debian" "fedora" ];
            default = "arch";
            description = "Which package manager the container uses.";
          };
          image = mkOption {
            type = types.str;
            default = defaultImage.${config.distro};
            description = "Container image. Changing it rebuilds the container.";
          };
          packages = mkOption {
            type = types.listOf types.str;
            default = [ ];
            description = "Packages from the distro's repositories.";
          };
          aur = mkOption {
            type = types.listOf types.str;
            default = [ ];
            description = "AUR packages (Arch only), installed with yay.";
          };
          apps = mkOption {
            type = types.listOf types.str;
            default = [ ];
            description = "Desktop apps to export to your app launcher.";
          };
          bins = mkOption {
            type = types.listOf types.str;
            default = [ ];
            description = "Commands to export to ~/.local/bin.";
          };
          init = mkOption {
            type = types.listOf types.str;
            default = [ ];
            description = "Shell commands run every time the container starts.";
          };
        };
      });

      cfg = config.distroboxes;

      configFile = pkgs.writeText "distroboxes.json" (builtins.toJSON {
        containers = lib.mapAttrs (_: c: {
          inherit (c) distro image packages aur apps bins init;
        }) cfg;
      });

      sync = pkgs.writeShellApplication {
        name = "distrobox-sync";
        # podman and distrobox come from the system (rootless podman needs
        # the setuid newuidmap in /run/wrappers), see the service's PATH
        runtimeInputs = with pkgs; [ jq coreutils gnused gnugrep libnotify ];
        bashOptions = [ "nounset" "pipefail" ];   # the script handles its own errors
        text = builtins.readFile ./distrobox-sync.sh;
      };
    in
    {
      options.distroboxes = mkOption {
        type = types.attrsOf container;
        default = { };
        description = "Distrobox containers to manage. See Distrobox.nix.";
      };

      config = {
        # Your containers
        distroboxes.arch = {
          packages = [ ];
          # aur  = [ ];
          # apps = [ ];
          # bins = [ ];
        };

        systemd.user.services.distrobox-sync = {
          Unit = {
            Description = "Bring the distrobox containers in line with the Nix config";
            After = [ "network-online.target" ];
          };
          Service = {
            Type = "oneshot";
            ExecStart = "${sync}/bin/distrobox-sync ${configFile}";
            Environment = [
              "PATH=/run/wrappers/bin:/run/current-system/sw/bin:/etc/profiles/per-user/${config.home.username}/bin"
            ];
            TimeoutStartSec = "1h";   # first runs pull images and install everything
          };
          # No Install section: it only runs when a rebuild starts it (below).
        };

        # Sync after every rebuild, in the background so the rebuild doesn't wait
        # for downloads. If a sync is already running, this one is skipped.
        home.activation.distroboxSync = lib.hm.dag.entryAfter [ "reloadSystemd" ] ''
          run ${pkgs.systemd}/bin/systemctl --user start --no-block distrobox-sync.service || true
        '';
      };
    };
  };
}
