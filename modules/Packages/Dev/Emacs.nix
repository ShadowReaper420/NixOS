{den, ... }:
{
  den.aspects.emacs = {
    nixos = {pkgs, ...}: {

      services.emacs = {
        enable = true;
        package = pkgs.emacs;

      };

      environment.systemPackages = with pkgs; [
        #libtool
        #libvterm
        emacsPackages.vterm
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
        rust-analyzer
      ];

      programs.direnv = {
        enable = true;
      };


    };

    # Doom Emacs config, managed by Home Manager.
    #
    # The config lives in ./_doom (the leading underscore keeps import-tree from
    # loading the .nix snippet templates inside it as flake modules).
    #
    # It is deployed to ~/.config/doom. A `doom-sync` user service installs Doom
    # into ~/.config/emacs if it is missing, and runs `doom sync` whenever
    # init.el or packages.el change. config.el and the other .el files are read
    # at startup, so they never need a sync.
    #
    # Tweak per user from any homeManager block, e.g.:
    #   doom.mutable = true;
    homeManager = { config, lib, pkgs, ... }:
    let
      cfg = config.doom;

      emacsDir = "${config.xdg.configHome}/emacs";
      doomDir = "${config.xdg.configHome}/doom";
      stateDir = "${config.xdg.stateHome}/doom-nix";

      # Only these two files decide what `doom sync` has to do.
      syncHash = builtins.hashString "sha256"
        (builtins.readFile ./_doom/init.el + builtins.readFile ./_doom/packages.el);

      doomSync = pkgs.writeShellApplication {
        name = "doom-nix-sync";
        runtimeInputs = with pkgs; [
          cfg.emacsPackage git ripgrep fd coreutils findutils gnutar gzip
        ];
        text = ''
          export EMACSDIR=${lib.escapeShellArg emacsDir}
          export DOOMDIR=${lib.escapeShellArg doomDir}
          state_dir=${lib.escapeShellArg stateDir}
          want=${syncHash}

          mkdir -p "$state_dir"

          if [ ! -x "$EMACSDIR/bin/doom" ]; then
            if [ -d "$EMACSDIR" ] && [ -n "$(ls -A "$EMACSDIR")" ]; then
              echo "doom-nix: $EMACSDIR exists but has no bin/doom; leaving it alone" >&2
              exit 1
            fi
            ${if cfg.installDoom then ''
              echo "doom-nix: installing Doom Emacs into $EMACSDIR"
              git clone --depth 1 https://github.com/doomemacs/doomemacs "$EMACSDIR"
              rm -f "$state_dir/sync-hash"
            '' else ''
              echo "doom-nix: Doom isn't installed in $EMACSDIR and doom.installDoom is off" >&2
              exit 1
            ''}
          fi

          have="$(cat "$state_dir/sync-hash" 2>/dev/null || true)"
          if [ "$have" = "$want" ] && [ "''${1:-}" != "--force" ]; then
            echo "doom-nix: init.el and packages.el unchanged, nothing to sync"
            exit 0
          fi

          echo "doom-nix: running doom sync"
          "$EMACSDIR/bin/doom" sync </dev/null
          echo "$want" > "$state_dir/sync-hash"
          echo "doom-nix: done (restart Emacs, or the emacs daemon, to pick it up)"
        '';
      };
    in
    {
      options.doom = {
        enable = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = "Deploy the Doom Emacs config from ./_doom to ~/.config/doom.";
        };

        emacsPackage = lib.mkOption {
          type = lib.types.package;
          default = pkgs.emacs;
          description = "Emacs used to run doom sync. Keep it the same as services.emacs.package.";
        };

        mutable = lib.mkOption {
          type = lib.types.bool;
          default = false;
          description = ''
            Symlink ~/.config/doom straight to your checkout of this repo
            (doom.sourcePath) instead of the Nix store, so you can edit the
            config from inside Emacs and see changes without a rebuild.
          '';
        };

        sourcePath = lib.mkOption {
          type = lib.types.str;
          default = "${config.home.homeDirectory}/NixOS-Dev/Nixos/modules/Packages/Dev/_doom";
          description = "Where ./_doom lives on disk. Only used when doom.mutable is on.";
        };

        installDoom = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = "Clone Doom Emacs into ~/.config/emacs if it isn't there yet.";
        };

        autoSync = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = "Run doom sync automatically when init.el or packages.el change.";
        };
      };

      config = lib.mkIf cfg.enable (lib.mkMerge [
        {
          xdg.configFile."doom" =
            if cfg.mutable then {
              source = config.lib.file.mkOutOfStoreSymlink cfg.sourcePath;
            } else {
              source = ./_doom;
              # A real directory of symlinks, so Doom can still write custom.el.
              recursive = true;
            };

          home.packages = [
            pkgs.lazygit # snippets/lazygit.el
            pkgs.git
            doomSync # run `doom-nix-sync --force` to sync by hand
          ];
        }

        (lib.mkIf cfg.autoSync {
          systemd.user.services.doom-sync = {
            Unit = {
              Description = "Install Doom Emacs and run doom sync when its config changes";
              # Give up after 5 failed tries in 10 minutes (e.g. no network).
              StartLimitIntervalSec = 600;
              StartLimitBurst = 5;
            };
            Service = {
              Type = "oneshot";
              ExecStart = "${doomSync}/bin/doom-nix-sync";
              # A first install can take several minutes.
              TimeoutStartSec = "infinity";
              Restart = "on-failure";
              RestartSec = 30;
            };
            # Checked at every login; it exits right away when nothing changed.
            Install.WantedBy = [ "default.target" ];
          };

          # Kick it after a switch. Runs in the background so a long
          # first-time install never holds up nixos-rebuild.
          home.activation.doomSync = lib.hm.dag.entryAfter [ "reloadSystemd" ] ''
            if ${pkgs.systemd}/bin/systemctl --user show-environment >/dev/null 2>&1; then
              run ${pkgs.systemd}/bin/systemctl --user start --no-block doom-sync.service || true
            fi
          '';
        })
      ]);
    };

  };
}
