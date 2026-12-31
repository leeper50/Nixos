{
  config,
  globals,
  lib,
  localLib,
  systemType,
  pkgs,
  secrets,
  ...
}:
let
  devices = {
    all = devices.desktops ++ devices.mobiles ++ devices.servers;
    desktops = [
      "kyne"
      "mara"
      "xarxes"
    ];
    mobiles = [
      "moto-g"
      "tablet"
      "phone"
    ];
    servers = [ "lorkhan" ];
  };
  folders = {
    "Desktops" = {
      devices = devices.desktops ++ devices.servers;
      id = "zmytz-ewbvk";
      ignores = [
        "(?d).idea/workspace.xml"
        "(?d)*.aux"
        "(?d)*.class"
        "(?d)*.exe"
        "(?d)*.fdb_latexmk"
        "(?d)*.fls"
        "(?d)*.synctex.gz"
        "(?d)a.out"
      ];
    };
    "Downloads" = {
      devices = devices.desktops ++ devices.servers;
      id = "wdxge-fcb6f";
      ignores = [
        "(?d)*.crdownload"
        "(?d)*.surge"
        "(?d)*.part"
      ];
      path = "${config.local.syncthing.home}/Downloads";
    };
    "FreeTube" = {
      devices = devices.desktops ++ devices.servers;
      id = "kembu-qwjnf";
      ignores = [
        "(?i)*cache"
        "SingletonCookie"
        "SingletonLock"
        "SingletonSocket"
      ];
      path =
        if systemType == "NixDarwin" then
          "${config.local.syncthing.home}/Library/Application Support/FreeTube"
        else
          "${config.local.syncthing.home}/.var/app/io.freetubeapp.FreeTube/config/FreeTube";
    };
    "GlobalShare" = {
      devices = devices.all;
      id = "urm2m-gt7xq";
      ignores = [ "~$*.xlsx" ];
    };
    "Notes" = {
      devices = devices.all;
      id = "extbw-xzgpn";
      ignores = [
        "workspace-mobile.json"
        "workspace.json"
      ];
    };
    "Phone" = {
      devices = devices.all;
      id = "2sfej-bdebv";
    };
    "Tablet" = {
      devices = lib.filter (name: name != "phone") (devices.all);
      id = "3an97-7phbm";
    };
  };
  defaultIgnores = [
    ".git"
    "(?d)__pycache__"
    "(?d)._*"
    "(?d).DS_Store"
    "(?d).svelte-kit"
    "(?d).terraform"
    "(?d).Trash-*"
    "(?d).venv"
    "(?d)*.pyc"
    "(?d)desktop.ini"
    "(?d)node_modules"
    "(?d)Thumbs.db"
    "(?d)venv"
  ];
  enabledFolders = lib.mapAttrs (name: folder: {
    inherit (folder) devices id;
    ignores = defaultIgnores ++ folder.ignores or [ ];
    path = folder.path or "${config.local.syncthing.home}/Sync/${name}";
    type = folder.type or config.local.syncthing.folder_type;
  }) (lib.filterAttrs (_: folder: lib.elem globals.hostName folder.devices) folders);
  buildStignore = pkgs.writeShellApplication {
    name = "build-stignore";
    text = ''
      # write_stglobalignore <folder path> <pattern>...
      write_stglobalignore() {
        local dir="$1"
        shift
        mkdir -p "$dir"
        rm -f "$dir/.stignore"
        rm -f "$dir/.stglobalignore"
        printf '%s\n' "#include .stglobalignore" > "$dir/.stignore"
        printf '%s\n' "$@" > "$dir/.stglobalignore"
      }

      # write_stignore <folder path> <pattern>...
      # For receiveonly folders:
      # .stignore is never synced, so write the patterns there
      write_stignore() {
        local dir="$1"
        shift
        mkdir -p "$dir"
        rm -f "$dir/.stignore"
        printf '%s\n' "$@" > "$dir/.stignore"
      }

    ''
    + lib.concatStrings (
      lib.mapAttrsToList (_: folder: ''
        ${
          if folder.type == "receiveonly" then "write_stignore" else "write_stglobalignore"
        } ${lib.escapeShellArg folder.path} ${lib.escapeShellArgs folder.ignores}
      '') enabledFolders
    );
  };
in
{
  options.local.syncthing = {
    enable = lib.mkEnableOption "Whether to run Syncthing and join the shared folders.";
    folder_type = lib.mkOption {
      default = "sendreceive";
      type = lib.types.str;
    };
    home = lib.mkOption {
      default = "/home/walter";
      type = lib.types.str;
    };
  };
  config = lib.mkIf config.local.syncthing.enable (
    lib.mkMerge [
      {
        assertions = [
          {
            assertion = globals.hostName != null && lib.elem globals.hostName devices.all;
            message = "local.syncthing: host '${toString globals.hostName}' is not a known syncthing device";
          }
        ];
        age.secrets."user_walter_clear.age" = {
          file = "${secrets}/user_walter_clear.age";
        }
        // lib.optionalAttrs (systemType == "Nixos") {
          group = "walter";
          owner = "walter";
        };
        services.syncthing = {
          enable = true;
          guiAddress = "0.0.0.0:8384";
          settings = {
            devices = {
              "kyne".id = "OO2HOLH-QXRS2H2-TMIJOF6-IJX7DHR-CX44KSR-AVQBAG5-5SRE73T-QGHATQQ";
              "lorkhan".id = "IVLPLIJ-7T2AQ35-I6QOUPL-TXM7D43-QSW2PF3-CDD3FVF-IJHJ6H4-QYXHFQ4";
              "mara".id = "C4SX6CY-XCTV4RT-QYKDWN3-72ERWJ4-2BXI5VW-YDABL22-PYWQSAC-YSF7YQI";
              "moto-g".id = "5NSRNJQ-XGLQYCX-M3ZKVYC-KDP3MMU-JJQWBBC-CSKWW6Y-FEUAHDW-YSZFQAA";
              "phone".id = "LBLFNCY-MRGPFRW-XOIMRGV-T4Q57PM-CEA3YTC-P5YIPGG-3BBOH45-XLADQAL";
              "tablet".id = "PBXQVP4-BPXY3EV-U45PSLY-ZTYAEKP-L4VJKS5-SJ2B6EE-5DZOUKV-PZKFJQZ";
              "xarxes".id = "MGESDGN-2WDZUXZ-2KVQYEH-X6P7F7C-5HQGBNZ-7LYP4AC-SSSCA5I-JCOTLAX";
            };
            folders = lib.mapAttrs (_: folder: {
              inherit (folder)
                devices
                id
                path
                type
                ;
            }) enabledFolders;
            options.relaysEnabled = false;
          };
        };
      }
      (lib.optionalAttrs (systemType == "Nixos") {
        networking.firewall = localLib.mkFirewallRules {
          service = "syncthing";
          sources = globals.networking.lan.subnets;
          tcpPorts = [ 22000 ] ++ lib.optional (!config.services.caddy.enable) 8384;
          udpPorts = [
            22000
            21027
          ];
        };
        services.caddy.virtualHosts = lib.mkIf config.services.caddy.enable (
          localLib.mkCaddyVirtualHosts {
            sync = "reverse_proxy 127.0.0.1:8384";
          }
        );
        services.syncthing = {
          configDir = "${config.local.syncthing.home}/Sync/.config/syncthing";
          databaseDir = "${config.local.syncthing.home}/Sync/.config/syncthing";
          dataDir = "${config.local.syncthing.home}/Sync";
          group = "walter";
          guiPasswordFile = config.age.secrets."user_walter_clear.age".path;
          settings.gui.user = "walter";
          user = "walter";
        };
        systemd.services.build-stignore = {
          description = "Populate .stignore files for all shares.";
          before = [ "syncthing.service" ];
          wantedBy = [ "syncthing.service" ];
          serviceConfig = {
            ExecStart = lib.getExe buildStignore;
            Group = config.services.syncthing.group;
            RemainAfterExit = true;
            Type = "oneshot";
            User = config.services.syncthing.user;
          };
        };
      })
      (lib.optionalAttrs (systemType == "NixDarwin") {
        launchd.agents.build-stignore = {
          enable = true;
          config = {
            ProgramArguments = [ (lib.getExe buildStignore) ];
            RunAtLoad = true;
          };
        };
        services.syncthing.guiCredentials = {
          passwordFile = config.age.secrets."user_walter_clear.age".path;
          username = "walter";
        };
      })
    ]
  );
}
