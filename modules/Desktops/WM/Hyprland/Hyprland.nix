{den, inputs, ...}:
{


  flake-file = {

    inputs = {

      hyprland = {
        url = "github:hyprwm/Hyprland";   
      };

      split-monitor-workspaces = {
        url = "github:zjeffer/split-monitor-workspaces";
        flake = false;
      };

      noctalia = {
        url = "github:noctalia-dev/noctalia-shell";
        #inputs.nixpkgs.follows = "nixpkgs";
      };

      # Window open/close shader animations (see windowShade below)
      hyprwindowshade = {
        url = "github:ManofJELLO/HyprWindowShade";
        flake = false;
      };
      hyprland-shaders = {
        url = "github:jbuck95/Hyprland-Shader";
        flake = false;
      };


    };

  };

  den.aspects.hyprland = {

    includes = with den.aspects; [
      dolphin
      stylix
      sddm
      which-key
      #keepassxc
      #rofi

    ];


    imports = [
      #inputs.dms.nixosModules.dank-material-shell
    ];


    nixos = {pkgs, inputs', ...}: {

      environment.systemPackages = 
      (with pkgs; [
        rofi
        kitty
        wayland-utils
        awww
        wl-clipboard
        cliphist   # clipboard history (hyprland.start)
        playerctl  # media keys
        kdePackages.kwallet
        hyprshot
        linux-wallpaperengine
        inputs.noctalia.packages.${pkgs.stdenv.hostPlatform.system}.default
        hyprpolkitagent

      ]);

      #programs.dank-material-shell.enable = true;

      programs.hyprland = {
        enable = true;
        xwayland.enable = true;
        package = inputs.hyprland.packages.${pkgs.stdenv.system}.hyprland;
        portalPackage = inputs.hyprland.packages.${pkgs.stdenv.system}.xdg-desktop-portal-hyprland;

      };

      security.polkit.enable = true;

      # Unlock the "kdewallet" wallet with the login password at SDDM login.
      # SDDM's own PAM service just pulls in "login", so it is enabled there.
      # pam_kwallet_init (started in the hyprland.start hook) hands it to kwalletd.
      security.pam.services.login.kwallet.enable = true;






      xdg = {

        portal = {
          config.hyprland = {
            default = ["hyprland" "gtk"];
            "org.freedesktop.impl.portal.FileChooser" = ["luciole" "kde"];
            "org.freedesktop.impl.portal.Secret" = "kwallet";
          }; 

          # Every backend named above has to be installed, or its calls fail.
          # programs.hyprland already adds the hyprland and gtk portals.
          extraPortals = [
            inputs.luciole.packages.${pkgs.stdenv.hostPlatform.system}.default  # FileChooser
            pkgs.kdePackages.xdg-desktop-portal-kde  # FileChooser fallback
            pkgs.kdePackages.kwallet                 # Secret (also registers its D-Bus services)
          ];



        };


        mime = {
          enable = true;
          addedAssociations = {
            "inode/directory" = [
              "org.kde.dolphin.desktop"
              "thunar.desktop"
            ];
          };
          defaultApplications = {
            "inode/directory" = [
              "org.kde.dolphin.desktop"
              #"thunar.desktop"
            ];
            "text/html" = "one.ablaze.floorp.desktop";
            "x-scheme-handler/http" = "one.ablaze.floorp.desktop";
            "x-scheme-handler/https" = "one.ablaze.floorp.desktop";
            "x-scheme-handler/about" = "one.ablaze.floorp.desktop";
            "x-scheme-handler/unknown" = "one.ablaze.floorp.desktop";
          };

        };
      };

      environment.sessionVariables = {
        QT_QPA_PLATFORMTHEME = "qt6ct";
        QT_STYLE_OVERRIDE = "kvantum";
      };
    };

    homeManager = { config, pkgs, lib, ... }:
    let
      lua = lib.generators.mkLuaInline;

      hyprctl = "${inputs.hyprland.packages.${pkgs.stdenv.hostPlatform.system}.hyprland}/bin/hyprctl";

      # ── Window open/close shader animations (HyprWindowShade plugin) ──
      # autoload: load the plugin at every login. Leave it off until
      # `hyprwindowshade-load` has run cleanly by hand for a while: a plugin
      # that crashes at load takes the session down with it.
      # open/close: a shader from shaders/ here (hexagon) or from the
      # jbuck95/Hyprland-Shader collection (e.g. "smoke", "fire", "dissolve").
      windowShade = {
        autoload = false;
        open     = "hexagon";
        close    = "hexagon";
      };

      hyprPkg = inputs.hyprland.packages.${pkgs.stdenv.hostPlatform.system}.hyprland;

      # Built with Hyprland's own stdenv and inputs, so it always matches the
      # compositor it's loaded into.
      windowShadePlugin = hyprPkg.stdenv.mkDerivation {
        pname = "hyprwindowshade";
        version = inputs.hyprwindowshade.shortRev or "git";
        src = inputs.hyprwindowshade;
        nativeBuildInputs = [ pkgs.pkg-config ];
        buildInputs = [ hyprPkg ] ++ hyprPkg.buildInputs;
        # Newer Hyprland rounds each corner separately; the plugin still
        # reads a single radius. (No-op once upstream catches up.)
        postPatch = ''
          substituteInPlace Hooks.cpp --replace-quiet \
            "(float)elem->m_data.round;" "elem->m_data.round.max();"
        '';
        installPhase = ''
          install -Dm755 HyprWindowShade.so $out/lib/HyprWindowShade.so
        '';
      };

      windowShaders = pkgs.runCommand "hypr-window-shaders" { } ''
        mkdir -p $out
        cp -r ${inputs.hyprland-shaders}/shaders/. $out/
        chmod -R u+w $out
        cp ${./shaders}/*_open.glsl $out/open/
        cp ${./shaders}/*_close.glsl $out/close/
      '';

      windowShadeSo = "${windowShadePlugin}/lib/HyprWindowShade.so";

      # The close shader's own length (its "// @duration"), in ms. The columns
      # layout holds the view still for this long after a close, so the
      # animation isn't cut short by the view scrolling to the next window.
      closeShaderSrc =
        let local = ./shaders + "/${windowShade.close}_close.glsl"; in
        if builtins.pathExists local then local
        else "${inputs.hyprland-shaders}/shaders/close/${windowShade.close}_close.glsl";
      closeDurationMs =
        let
          found = lib.findFirst (m: m != null) null
            (map (builtins.match ".*@duration[[:space:]]+([0-9.]+).*")
              (lib.splitString "\n" (builtins.readFile closeShaderSrc)));
        in
        if found == null then 0 else builtins.floor (builtins.fromJSON (builtins.head found) * 1000);

      columnFramesPython = pkgs.python3.withPackages (ps: [ ps.pygobject3 ps.pycairo ]);

      # Draws a frame around each column of lua/columns.lua (see column-frames.py).
      columnFrames = pkgs.stdenvNoCC.mkDerivation {
        pname = "hypr-column-frames";
        version = "1";
        dontUnpack = true;
        nativeBuildInputs = [ pkgs.wrapGAppsHook3 pkgs.gobject-introspection ];
        buildInputs = [ pkgs.gtk3 pkgs.gtk-layer-shell ];
        installPhase = ''
          runHook preInstall
          install -Dm755 ${./column-frames.py} $out/bin/hypr-column-frames
          substituteInPlace $out/bin/hypr-column-frames \
            --replace-fail "#!/usr/bin/env python3" "#!${columnFramesPython}/bin/python3"
          runHook postInstall
        '';
      };

      reloadHyprland = ''
        (
          XDG_RUNTIME_DIR=''${XDG_RUNTIME_DIR:-/run/user/$(id -u)}
          if [[ -d "$XDG_RUNTIME_DIR/hypr" ]]; then
            for i in $(${hyprctl} instances -j | ${pkgs.jq}/bin/jq -r '.[].instance'); do
              ${hyprctl} -i "$i" reload config-only
            done
          fi
        )
      '';

      bind     = key: action: { _args = [ key (lua action) ]; };
      bindWith = key: action: opts: { _args = [ key (lua action) opts ]; };

      luaPlugins = pkgs.linkFarm "hypr-lua-plugins" [
        { name = "split-monitor-workspaces"; path = inputs.split-monitor-workspaces; }
      ];


      c = config.lib.stylix.colors;   # base16 palette, hex without "#

      gradient = a: b: alpha:
      lua ''{ colors = { "rgba(${c.${a}}${alpha})", "rgba(${c.${b}}${alpha})" }, angle = 45 }'';

      active   = gradient "base0E" "base06" "ff";
      inactive = gradient "base07" "base04" "cc";

    in
    {
      # Load or unload HyprWindowShade in the running session (see windowShade).
      # A reload afterwards re-applies the rules to windows that are already open.
      home.packages = [
        (pkgs.writeShellScriptBin "hyprwindowshade-load" ''
          ${hyprctl} plugin load ${windowShadeSo} && ${hyprctl} reload
        '')
        (pkgs.writeShellScriptBin "hyprwindowshade-unload" ''
          ${hyprctl} plugin unload ${windowShadeSo}
        '')
      ];


      systemd.user.services.hypr-column-frames = {
        Unit = {
          Description = "Frames around Hyprland layout columns";
          PartOf = [ "hyprland-session.target" ];
          After = [ "hyprland-session.target" ];
        };
        Service = {
          ExecStart = lib.escapeShellArgs [
            "${columnFrames}/bin/hypr-column-frames"
            "--width" "4"
            "--radius" "12"
            "--color-normal" "${c.base03}b0"
            "--color-focus" "${c.base0D}ff"
            "--color-locked" "${c.base08}ff"
          ];
          Restart = "on-failure";
          RestartSec = 2;
        };
        Install.WantedBy = [ "hyprland-session.target" ];
      };

      xdg.configFile = lib.genAttrs
        ([ "hypr/hyprland.lua" ]
          ++ map (name: "hypr/${name}.lua") (builtins.attrNames config.wayland.windowManager.hyprland.extraLuaFiles))
        (_: { onChange = reloadHyprland; });

      wayland.windowManager.hyprland = {
        enable = true;
        configType = "lua";


        package = null;
        portalPackage = null;

        settings = {
          env = [
            { _args = [ "XCURSOR_SIZE" "24" ]; }
            { _args = [ "HYPRCURSOR_SIZE" "24" ];}
            # { _args = ["QT_QPA_PLATFORMTHEME" "qt6ct"]; }
            { _args = [ "NIXOS_OZONE_WL" "1" ]; }
          ];

          monitor = [
            {
              output = "DP-2";
              bitdepth = 10;
            }
          ];


          config = {
            general = {
              gaps_in = 5;
              gaps_out = 10;
              border_size = 4;
              resize_on_border = true;
              col = {
                active_border   = active;
                inactive_border = inactive;
              };

              allow_tearing = false;
              # lua/columns.lua: scrolling columns, each with its own inner layout.
              # Set back to "scrolling" for the built-in layout.
              layout = "lua:columns";
            };

            group.col = {
              border_active          = active;
              border_inactive        = inactive;
              border_locked_active   = active;
              border_locked_inactive = inactive;
            };

            decoration = {
              rounding = 10;
              rounding_power = 2;
              active_opacity = 1.0;
              inactive_opacity = 1.0;
              shadow = {
                enabled = true;
                range = 4;
                render_power = 3;
                color = lua "0xee1a1a1a";
              };
              blur = {
                enabled = true;
                size = 3;
                passes = 1;
                vibrancy = 0.1696;
              };
            };

            animations.enabled = true;
            dwindle.preserve_split = true;
            master.new_status = "master";
            scrolling = {

              fullscreen_on_one_column = true;
              column_width = 0.5;
              explicit_column_widths = "0.5, 0.667, 1.0";
              follow_focus = false;

            };

            misc = {
              disable_autoreload = true;
              force_default_wallpaper = -1;
              disable_hyprland_logo = false;
              enable_anr_dialog = false;
            };

            input = {
              kb_layout = "us";
              follow_mouse = 1;
              sensitivity = 0;
              touchpad.natural_scroll = false;
            };
          };

          on = [
            { _args = [ "hyprland.start" (lua ''
              function()
              hl.exec_cmd("awww-daemon")
              hl.exec_cmd("wl-paste --type text --watch cliphist store")
              hl.exec_cmd("wl-paste --type image --watch cliphist store")
              hl.exec_cmd("noctalia")
              hl.exec_cmd("spotify")
              hl.exec_cmd("flatpak run com.discordapp.Discord")
              hl.exec_cmd("kitty --class scratch-term")
              hl.exec_cmd("systemctl --user start hyprpolkitagent")
              hl.exec_cmd("${pkgs.kdePackages.kwallet-pam}/libexec/pam_kwallet_init")
              ${lib.optionalString windowShade.autoload ''hl.exec_cmd("${hyprctl} plugin load ${windowShadeSo}")''}
              end

            '' )]; }

          ];


          curve = [
            { _args = [ "wind"   { type = "bezier"; points = lua "{ {0.05, 0.9}, {0.1, 1.05} }"; } ]; }
            { _args = [ "winIn"  { type = "bezier"; points = lua "{ {0.1, 1.1}, {0.1, 1.1} }"; } ]; }
            { _args = [ "winOut" { type = "bezier"; points = lua "{ {0.3, -0.3}, {0, 1} }"; } ]; }
            { _args = [ "liner"  { type = "bezier"; points = lua "{ {1, 1}, {1, 1} }"; } ]; }
          ];

          animation = [
            { leaf = "windows";     enabled = true; speed = 6;  bezier = "wind";    style = "slide"; }
            { leaf = "windowsIn";   enabled = true; speed = 6;  bezier = "winIn";   style = "slide"; }
            { leaf = "windowsOut";  enabled = true; speed = 5;  bezier = "winOut";  style = "slide"; }
            { leaf = "windowsMove"; enabled = true; speed = 5;  bezier = "wind";    style = "slide"; }
            { leaf = "border";      enabled = true; speed = 1;  bezier = "liner"; }
            { leaf = "borderangle"; enabled = true; speed = 30; bezier = "liner";   style = "once"; }
            { leaf = "fade";        enabled = true; speed = 10; bezier = "default"; }
            { leaf = "workspaces";  enabled = true; speed = 6;  bezier = "wind";    style = "slidevert";}
          ];


          bind = [

            # Columns layout (lua/columns.lua). In a locked column, focus and
            # move keys stay inside the column.
            (bind "SUPER + M"          ''hl.dsp.layout("colresize 1.0")'')
            (bind "SUPER + V"          ''hl.dsp.layout("colresize +conf")'')
            (bind "SUPER + left"       ''hl.dsp.layout("focus l")'')
            (bind "SUPER + right"      ''hl.dsp.layout("focus r")'')
            (bind "SUPER + up"         ''hl.dsp.layout("focus u")'')
            (bind "SUPER + down"       ''hl.dsp.layout("focus d")'')
            (bind "SUPER + period"     ''hl.dsp.layout("movewin r")'')
            (bind "SUPER + comma"      ''hl.dsp.layout("expel")'')
            (bind "SUPER + C"          ''hl.dsp.layout("lock")'')
            (bind "SUPER + SHIFT + C"  ''hl.dsp.layout("inner next")'')
            # Set the focused column's inner layout directly
            (bind "SUPER + ALT + D"    ''hl.dsp.layout("inner dwindle")'')
            (bind "SUPER + ALT + C"    ''hl.dsp.layout("inner center")'')
            (bind "SUPER + ALT + M"    ''hl.dsp.layout("inner master")'')
            (bind "SUPER + SHIFT + RETURN" ''hl.dsp.layout("master")'')  # master layout: focused window becomes the master
            # Groups (tabs): several windows in one tile, with a tab bar
            (bind "SUPER + G"          ''hl.dsp.group.toggle()'')                        # make / break a group
            (bind "SUPER + SHIFT + G"  ''hl.dsp.window.move({ out_of_group = true })'')  # pull this window out
            (bind "SUPER + Tab"        ''hl.dsp.group.next()'')
            (bind "SUPER + SHIFT + Tab" ''hl.dsp.group.prev()'')
            (bind "SUPER + CTRL + SHIFT + left"  ''hl.dsp.window.move({ into_group = "l" })'')  # into the group beside it
            (bind "SUPER + CTRL + SHIFT + right" ''hl.dsp.window.move({ into_group = "r" })'')
            (bind "SUPER + CTRL + left"  ''hl.dsp.layout("movewin l")'')
            (bind "SUPER + CTRL + right" ''hl.dsp.layout("movewin r")'')
            (bind "SUPER + ALT + left"   ''hl.dsp.layout("focuscol l")'')
            (bind "SUPER + ALT + right"  ''hl.dsp.layout("focuscol r")'')

            # Unlocked: left/right move the whole column. Locked: they reorder
            # windows inside it. Up/down always reorder within the column.
            (bind "SUPER + SHIFT + left"  ''hl.dsp.layout("move l")'')
            (bind "SUPER + SHIFT + right" ''hl.dsp.layout("move r")'')
            (bind "SUPER + SHIFT + up"    ''hl.dsp.layout("move u")'')
            (bind "SUPER + SHIFT + down"  ''hl.dsp.layout("move d")'')

            (bind "SUPER + T"          ''hl.dsp.exec_cmd("kitty")'')
            (bind "SUPER + F"          ''hl.dsp.exec_cmd("flatpak run one.ablaze.floorp")'')
            #(bind "SUPER + E"          ''hl.dsp.exec_cmd("dolphin")'')
            (bind "SUPER + A"          ''hl.dsp.exec_cmd("~/.config/rofi/launchers/type-6/launcher.sh")'')
            (bind "SUPER + E"           ''hl.dsp.exec_cmd("App_Menu")'')
            (bind "SUPER + Q"          "hl.dsp.window.close()")
            (bind "SUPER + P"          ''hl.dsp.exec_cmd("hyprshot -m region --freeze --clipboard-only")'' )
            (bind "SUPER + SHIFT + P"  ''hl.dsp.exec_cmd("hyprshot -m window --freeze --clipboard-only")'' )



            #global keybinds
            # Flatpak Discord registers its shortcut through the portal, which may
            # file it under its Flatpak ID instead of "discord"; bind both until
            # `hyprctl globalshortcuts` shows which one it uses.
            (bindWith "T" ''hl.dsp.global("discord:discord-push-to-talk")'' { non_consuming = true; })
            (bindWith "Control_L" ''hl.dsp.global("discord:discord-push-to-talk")'' { non_consuming = true; })
            (bindWith "T" ''hl.dsp.global("com.discordapp.Discord:discord-push-to-talk")'' { non_consuming = true; })
            (bindWith "Control_L" ''hl.dsp.global("com.discordapp.Discord:discord-push-to-talk")'' { non_consuming = true; })
            #(bindWith "mouse:276" ''hl.dsp.send_key_state({ mods = "ALT", key = "T", state = "down", window = "class:^(discord)$" })'' { non_consuming = true; })
            #(bindWith "mouse:276" ''hl.dsp.send_key_state({ mods = "ALT", key = "T", state = "up",   window = "class:^(discord)$" })'' { non_consuming = true; release = true; })


            (bind "SUPER + S" ''hl.dsp.exec_cmd("Scratchpad_Menu")'')
            # Stash toggle: sends the focused window to special:stash, or, when
            # it's already there, back to the workspace it came from (or the
            # monitor's current one, if that's no longer known, e.g. after a reload).
            (bind "SUPER + SHIFT + S" ''
              function()
                local w = hl.get_active_window()
                if not w then return end
                _G.stash_origin = _G.stash_origin or {}
                local id = w.stable_id
                local ws = w.workspace
                if ws and ws.name == "special:stash" then
                  local back = _G.stash_origin[id]
                  if not back and w.monitor and w.monitor.active_workspace then
                    back = tostring(w.monitor.active_workspace.id)
                  end
                  _G.stash_origin[id] = nil
                  if back then
                    hl.dispatch(hl.dsp.window.move({ workspace = back, window = "stableid:" .. id }))
                  end
                else
                  _G.stash_origin[id] = ws and tostring(ws.id)
                  hl.dispatch(hl.dsp.window.move({ workspace = "special:stash", follow = false }))
                end
              end
            '')

            (bind "SUPER + W"          ''hl.dsp.window.float({ action = "toggle" })'')
            (bind "ALT + Return"       ''hl.dsp.window.fullscreen({ mode = "fullscreen" })'')


            (bindWith "SUPER + mouse:272" "hl.dsp.window.drag()"   { mouse = true; })
            (bindWith "SUPER + mouse:273" "hl.dsp.window.resize()" { mouse = true; })

            (bindWith "XF86AudioRaiseVolume" ''hl.dsp.exec_cmd("wpctl set-volume -l 1 @DEFAULT_AUDIO_SINK@ 5%+")'' { locked = true; repeating = true; })
            (bindWith "XF86AudioLowerVolume" ''hl.dsp.exec_cmd("wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-")''      { locked = true; repeating = true; })
            (bindWith "XF86AudioMute"        ''hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle")''     { locked = true; })
            (bindWith "XF86AudioPlay"        ''hl.dsp.exec_cmd("playerctl play-pause")''                           { locked = true; })
            (bindWith "XF86AudioNext"        ''hl.dsp.exec_cmd("playerctl next")''                                 { locked = true; })
            (bindWith "XF86AudioPrev"        ''hl.dsp.exec_cmd("playerctl previous")''                             { locked = true; })



          ];

          layer_rule = [
            {
              name = "column-frames";
              match.namespace = "^hypr-column-frames$";
              no_anim = true;
            }
          ];

          window_rule = [
            # Open/close shaders for every window. "_default" lets a more specific
            # rule (+shader_open:/+shader_close:) override them per app. Harmless
            # while the plugin isn't loaded.
            {
              name = "shade-open";
              match.class = ".*";
              tag = "+shader_open_default:${windowShaders}/open/${windowShade.open}_open.glsl";
            }
            {
              name = "shade-close";
              match.class = ".*";
              tag = "+shader_close_default:${windowShaders}/close/${windowShade.close}_close.glsl";
            }
            # Column colours for lua/columns.lua: windows in the focused column
            # are tagged col_focus. The locked column is shown by the
            # hypr-column-frames overlay instead of a border colour.
            {
              name = "column-focused";
              match = { tag = "col_focus"; focus = false; };
              border_color = gradient "base0D" "base0C" "ee";
            }
            {
              name = "column-framed";
              match.tag = "col_framed";
              border_size = 2;
            }
            {
              name = "column-center-background";
              match.tag = "col_bg";
              no_follow_mouse = true;
            }
            {
              name = "suppress-maximize-events";
              match.class = ".*";
              suppress_event = "maximize";
            }
            {
              name = "fix-xwayland-drags";
              match = {
                class = "^$";
                title = "^$";
                xwayland = true;
                float = true;
                fullscreen = false;
                pin = false;
              };
              no_focus = true;
            }
            {
              name = "move-hyprland-run";
              match.class = "hyprland-run";
              move = "20 monitor_h-120";
              float = true;
            }
            {
              name = "spotify-scratchpad";
              match.class = "(?i)^spotify$";
              workspace = "special:spotify silent";
            }
            {
              # Spotify sets its class late, so also match on the initial class
              name = "spotify-scratchpad-initial";
              match.initial_class = "(?i)^spotify$";
              workspace = "special:spotify silent";
            }
            {
              name = "discord-scratchpad";
              match.class = "(?i)^(discord|com\\.discordapp\\.discord)$";  # X11 / Wayland (Flatpak)
              workspace = "special:discord silent";
            }
            {
              name = "terminal-scratchpad";
              match.class = "^scratch-term$";
              workspace = "special:term silent";
            }
            # {
            #   name = "keepassxc-scratchpad";
            #   match.class = "(?i)^(org\\.keepassxc\\.)?keepassxc$";
            #   workspace = "special:keepassxc silent";
            # }
            {
              name = "quantframe-scratchpad";
              match.class = "(?i)^(.*\\.)?quantframe$";
              workspace = "special:quantframe silent";
            }
            {
              name = "prism-scratchpad";
              match.class = "(?i)^(org\\.prismlauncher\\.)?prismlauncher$";
              workspace = "special:prism silent";
            }
            {
              name = "steam-scratchpad";
              match.class = "(?i)^steam$";
              workspace = "special:steam silent";
            }
            {
              name = " lutris-scratchpad";
              match.class = "(?i)^(net\\.lutris\\.)?lutris$";
              workspace = "special:lutris silent";
            }
            {
              name = "wine-float";
              match = { xwayland = true; class = "\\.exe$"; };
              float = true;
            }
            {
              name =  "Emacs";
              match.class =  "^Emacs$";
              opacity = "0.8";
            }
             {
               name = "keepassXC";
               match.class = "(?i)^(org\\.keepassxc\\.)?keepassxc$";
               no_screen_share = true;
             }
            {
              name = "Dolphin";
              match.class = "(?i)^(org\\.kde\\.)?dolphin$";
              opacity = "0.8";
              no_screen_share = true;
            }
            {
              name = "Luciole";
              match.class = "^dev\\.noctalia\\.luciole(-chooser)?$";
              opacity = "0.8";
            }
            {
              name = "Gwenview";
              match.class = "(?i)^(org\\.kde\\.)?gwenview$";
              no_screen_share = true;
            }
            {
              name = "kitty";
              match.class = "^kitty$";
              opacity = "0.8";
            }
          ];
        };

        # Loops can't be expressed in `settings`, so this stays as a Lua module.
        # Home-manager generates the require() for it in hyprland.lua.
        extraLuaFiles = {

          # Registers the "columns" layout (general.layout = "lua:columns").
          "05-columns" = builtins.readFile ./lua/columns.lua;
          # Layout settings that come from elsewhere in the config (loads first).
          "04-columns-cfg" = "COLUMNS_CFG = { close_hold = ${toString closeDurationMs} }\n";


          "10-workspaces" = ''
            package.path = package.path .. ";${luaPlugins}/?.lua;${luaPlugins}/?/init.lua"
            local smw = require("split-monitor-workspaces")
            smw.setup({ workspace_count = 9 })   -- set to your count

            for i = 1, smw.get_amount_of_workspaces() do
            local key = tostring(i % 10)       -- workspace 10 on key 0
            hl.bind("SUPER + " .. key,           smw.workspace(tostring(i)))
            hl.bind("SUPER + SHIFT + " .. key,   smw.move_to_workspace_silent(tostring(i)))
            end
          '';


        };

      };
    };
  };
}
