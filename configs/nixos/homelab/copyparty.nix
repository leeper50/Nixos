{
  config,
  copyparty,
  globals,
  lib,
  localLib,
  pkgs,
  secrets,
  ...
}:
let
  ports.http = 3923;
in
{
  imports = [ copyparty.nixosModules.default ];

  options.local.copyparty.enable = lib.mkEnableOption "copyparty";

  config = lib.mkMerge [
    (lib.mkIf config.local.copyparty.enable {
      age.secrets."copyparty_walter_clear.age" = {
        file = "${secrets}/user_walter_clear.age";
        owner = "copyparty";
      };
      local.homepage.services.Copyparty = {
        category = "Files & Sharing";
        subDomain = "c";
        icon = "sh-copyparty.svg";
      };
      nixpkgs.overlays = [ copyparty.overlays.default ];
      services.copyparty = {
        accounts = {
          walter.passwordFile = config.age.secrets."copyparty_walter_clear.age".path;
        };
        enable = true;
        package = pkgs.copyparty-full;
        settings = {
          ansi = true; # Force colors
          dedup = true; # Enable symlink-based upload deduplication
          e2dsa = true; # Scan folders on startup
          e2ts = true; # Scan newly discovered files for metadata on startup
          grid = true; # Show grid/thumbnails by default
          hist = "/var/lib/copyparty"; # Where to store volume data (db, thumbs)
          name = "c.${globals.domains.devicePrimary}";
          no-robots = true;
          p = ports.http; # Port to run on
          theme = 0; # UI theme
          usernames = true;
        };
        volumes = {
          "/" = {
            access.rwmda = "walter";
            flags.hardlinkonly = true;
            path = "/srv/copyparty";
          };
          "/bulk" = {
            access.rwmda = "walter";
            flags.hardlinkonly = true;
            path = "/mnt/data/copyparty";
          };
          "/public" = {
            access = {
              r = "*";
              rwmda = "walter";
            };
            path = "/srv/copyparty/public";
          };
        };
      };
      systemd.services.copyparty.unitConfig.RequiresMountsFor = [ "/mnt/data" ];
    })
    (lib.mkIf (config.local.copyparty.enable && config.services.caddy.enable) {
      services = {
        caddy.virtualHosts = localLib.mkCaddyVirtualHosts {
          c = "reverse_proxy 127.0.0.1:${toString ports.http}";
        };
        copyparty.settings = {
          i = "127.0.0.1"; # Bind to local only
          rproxy = 1; # Which ip to associate clients with; [0]=tcp, [1]=origin
          xff-src = "lan"; # List of trusted reverse-proxy CIDRs
        };
      };
    })
    (lib.mkIf (config.local.copyparty.enable && !config.services.caddy.enable) {
      networking.firewall = localLib.mkFirewallRules {
        service = "copyparty";
        sources = globals.networking.lan.subnets;
        tcpPorts = [ ports.http ];
      };
      services.copyparty.settings.i = "0.0.0.0"; # Allow any clients (pending firewall)
    })
  ];
}
