# Common settings for all systems with a GUI (desktops).
# May also have cli settings for desktop specific tasks.
{
  globals,
  lib,
  osConfig,
  pkgs,
  systemType,
  ...
}:
let
  isHyprland = systemType == "Nixos" && osConfig.local.users.walter.desktop == "hyprland";
  isPlasma = systemType == "Nixos" && osConfig.local.users.walter.desktop == "plasma";
in
{
  imports = [
    ./accounts.nix
    ./browsers
    ./dev.nix
    ./rclone.nix
  ]
  ++ lib.optionals (systemType != "NixDarwin") [
    ./audio
    ./flatpak.nix
  ]
  # NixOS imports games.nix as a system module so it can set up steam.
  ++ lib.optional (systemType != "Nixos") ./games.nix
  ++ lib.optional isPlasma ./desktops/plasma.nix
  ++ lib.optionals isHyprland [
    ./desktops/hyprland.nix
    ./desktops/noctalia.nix
  ];
  options.local.homebrew.casks = lib.mkOption {
    default = [ ];
    description = "Homebrew casks to install on macOS, read by configs/darwin.";
    type = lib.types.listOf lib.types.str;
  };
  config = lib.mkMerge [
    {
      fonts.fontconfig.enable = true;
      local.fish.gui.enable = true;
      home = {
        file.".config/chezmoi/chezmoi.toml".text = ''
          encryption = "gpg"
          [gpg]
            recipient = "2F7A99CBD7D51B34F8921A6E6014E165D58C6C21"
        '';
        packages = with pkgs; [
          bitwarden-desktop
          bitwarden-cli
          chezmoi
          corefonts
          file
          fira-code
          fira-code-symbols
          fira-sans
          keepassxc
          libavif
          libjxl
          libwebp
          nixd
          nixfmt
          oxipng
          pistol
          qownnotes
        ];
        pointerCursor.enable = pkgs.stdenv.hostPlatform.isLinux;
      };
      programs = {
        alacritty = {
          enable = true;
          settings = {
            cursor = {
              style = "Underline";
              thickness = 0.15;
              unfocused_hollow = true;
            };
            env.TERM = "xterm-256color";
            scrolling = {
              history = 1000;
              multiplier = 3;
            };
            window = {
              blur = true;
              decorations = "full";
              decorations_theme_variant = "Dark";
              dimensions = {
                columns = 128;
                lines = 32;
              };
              dynamic_padding = true;
            };
          };
        };
        btop.enable = true;
        fastfetch.enable = true;
        git.settings = {
          core.autocrlf = false;
          credential.helper = "store";
          init.defaultBranch = "main";
          user = {
            email = globals.primaryEmail;
            name = globals.fullName;
          };
        };
        gpg = {
          enable = true;
          publicKeys = [
            {
              source = ../../../public.asc;
              trust = 5;
            }
          ];
          scdaemonSettings = {
            disable-ccid = true;
            pcsc-shared = true;
          };
        };
        kitty = {
          enable = true;
          extraConfig = ''
            background_blur 1
            disable_ligatures always
            map alt+left send_text all \x1b\x62
            map alt+right send_text all \x1b\x66
            map ctrl+left next_window
            map ctrl+right previous_window
          '';
          settings = {
            confirm_os_window_close = 0;
            enable_audio_bell = false;
            enabled_layouts = "splits:split_axis=auto";
            remember_window_size = "yes";
          };
        };
        lf = {
          previewer.source = pkgs.writeShellScript "pv.sh" ''
            #!/bin/sh
            file="$1"
            w="$2"
            h="$3"
            x="$4"
            y="$5"
            draw() {
              kitten icat --stdin no --transfer-mode stream --place "''${w}x''${h}@''${x}x''${y}" "$1" </dev/null >/dev/tty
              exit 1
            }
            case "$(file -Lb --mime-type "$file")" in 
              image/*)
                draw "$file"
                ;;
            esac
            pistol "$file"
          '';
          settings = {
            cleaner = "${pkgs.writeShellScript "lf-cleaner.sh" ''
              kitten icat --clear --stdin no --transfer-mode stream </dev/null >/dev/tty
            ''}";
          };
        };
        ssh = {
          enable = true;
          enableDefaultConfig = false;
          settings =
            lib.recursiveUpdate
              (lib.mapAttrs (n: _: {
                HostName = "${n}.${globals.domains.primary}";
              }) globals.networking.lan.hosts)
              {
                "*" = {
                  AddKeysToAgent = "no";
                  Compression = false;
                  ControlMaster = "auto";
                  ControlPath = "~/.ssh/master-%r@%n:%p";
                  ControlPersist = "10m";
                  ForwardAgent = false;
                  HashKnownHosts = false;
                  IdentityFile = "~/.ssh/id_ed25519";
                  Port = globals.sshPort;
                  ServerAliveCountMax = 3;
                  ServerAliveInterval = 15;
                  User = "walter";
                };
                "action-runner" = {
                  User = "root";
                };
                "tower" = {
                  HostName = "10.0.0.51";
                  Port = 22;
                  User = "root";
                };
                "mara" = {
                  HostName = "mara.local";
                };
              };
        };
      };
      services.gpg-agent = {
        enable = true;
        pinentry.package =
          if pkgs.stdenv.hostPlatform.isDarwin then pkgs.pinentry_mac else pkgs.pinentry-qt;
      };
    }
    (lib.mkIf (systemType != "NixDarwin") {
      # Get dolphin working with hyprland
      home.file.".config/menus/applications.menu".text = ''
        <!DOCTYPE Menu PUBLIC "-//freedesktop//DTD Menu 1.0//EN"
          "http://www.freedesktop.org/standards/menu-spec/menu-1.0.dtd">
        <Menu>
          <Name>Applications</Name>
          <DefaultAppDirs/>
          <DefaultDirectoryDirs/>
          <DefaultMergeDirs/>
        </Menu>
      '';
      home.packages = with pkgs; [
        blender
        czkawka
        feishin
        ffmpeg-full
        freac
        gimp
        imgbrd-grabber
        kdePackages.filelight
        kdePackages.kdenlive
        kdePackages.tokodon
        marktext
        onlyoffice-desktopeditors
        parsec-bin
        photocraft
        pulseaudio
        qt5.qttools
        remmina
        qview
        sqlitebrowser
        theclicker
        vlc
        yubioath-flutter
      ];
      programs = {
        alacritty.settings = {
          env.WINIT_X11_SCALE_FACTOR = "1";
          window.class = {
            instance = "Alacritty";
            general = "Alacritty";
          };
        };
        mpv = {
          bindings = {
            DOWN = "add volume -2";
            LEFT = "seek -5";
            RIGHT = "seek 5";
            UP = "add volume 2";
          };
          config = {
            interpolation = true;
            loop-file = "inf";
            profile = "gpu-hq";
            video-sync = "display-resample";
            volume = 30;
          };
          enable = true;
        };
        yt-dlp = {
          enable = true;
          extraConfig = ''
            # Output template
            -o "%(title)s.%(ext)s"
            # Filesystem options
            --mtime
            --restrict-filenames
            # Subtitle options
            --write-auto-subs
            --write-subs
            # Postprocessing options
            --compat-options no-keep-subs
            --embed-chapters
            --embed-info-json
            --embed-metadata
            --embed-subs
            --embed-thumbnail
            --xattrs
            # Sponsorblock options
            --sponsorblock-mark all
            --sponsorblock-remove interaction,intro,music_offtopic,preview,selfpromo,sponsor,outro
          '';
        };
        zathura = {
          enable = true;
          mappings = {
            "<Left>" = "navigate previous";
            "<Right>" = "navigate next";
          };
          options = {
            adjust-window = "best-fit";
            pages-per-row = 2;
            recolor = true;
          };
        };
      };
      services.wl-clip-persist.enable = true;
      xdg.configFile."mimeapps.list".force = true;
      xdg.mimeApps = {
        enable = true;
        defaultApplications = {
          # My stuff
          "inode/directory" = [
            "org.kde.dolphin.desktop"
            "Helix.desktop"
            "codium.desktop"
          ];
        };
        defaultApplicationPackages = with pkgs; [
          audacious
          helix
          kdePackages.ark
          kdePackages.dolphin
          firefox
          qview
          gimp
          mpv
          thunderbird
          zathura
        ];
      };
    })
    (lib.mkIf (systemType == "NixDarwin") {
      home = {
        activation = {
          setDefaultApps = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
            ${pkgs.duti}/bin/duti -s com.interversehq.qView public.image viewer
          '';
        };
        packages = with pkgs; [
          dbgate
          duti
          filezilla
          freetube
          vlc-bin
          wireguard-tools
        ];
      };
      local.homebrew.casks = [
        "elegoo-slicer"
        "freac"
        "netbird-app"
        "onlyoffice"
        "parsec"
        "qview"
      ];
    })
  ];
}
