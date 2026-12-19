{
  config,
  globals,
  lib,
  localLib,
  ...
}:
let
  dataDir = "/etc/docker/aurral";
  ports.http = 3003;
in
{
  options.local.aurral = {
    enable = lib.mkEnableOption "aurral music server";
    directories = lib.mkOption {
      description = "Directories for aurral to use";
      default = [ "/mnt/data/Media" ];
      type = lib.types.listOf lib.types.path;
    };
  };
  config = lib.mkMerge [
    (lib.mkIf config.local.aurral.enable {
      local.homepage.services.Aurral = {
        category = "Media Consumption";
        subDomain = "mu";
        icon = "sh-aurral.svg";
      };
      local.restic.backups.services = {
        exclude = [
          "${dataDir}/_staging"
          "${dataDir}/.cache"
        ];
        paths = [ dataDir ];
        user = "root";
      };
      systemd.services.docker-aurral.unitConfig.RequiresMountsFor = config.local.aurral.directories;
      virtualisation.oci-containers = {
        backend = "docker";
        containers.aurral = {
          environment = {
            DOWNLOAD_FOLDER = "/mnt/data/Media/Downloads";
            LIBRARY_FOLDER = "/mnt/data/Media/Music";
            PGID = "1000";
            PORT = toString ports.http;
            PUID = "1000";
            TZ = globals.timeZone;
          }
          // lib.optionalAttrs config.services.caddy.enable {
            TRUST_PROXY = "true";
          };
          extraOptions = [
            "--network=host"
          ];
          # renovate: datasource=docker
          image = "ghcr.io/lklynet/aurral:3.4@sha256:1e516567425226bbb61adb770c8746170c576b1e401f6cb7c2f973f200868399";
          volumes = [
            "${dataDir}:/config"
            "/etc/localtime:/etc/localtime:ro"
          ]
          ++ map (dir: "${dir}:${dir}") config.local.aurral.directories;
        };
      };
    })
    (lib.mkIf (config.local.aurral.enable && config.services.caddy.enable) {
      services.caddy.virtualHosts = localLib.mkCaddyVirtualHosts {
        mu = "reverse_proxy 127.0.0.1:${toString ports.http}";
      };
    })
    (lib.mkIf (config.local.aurral.enable && !config.services.caddy.enable) {
      networking.firewall = localLib.mkFirewallRules {
        service = "aurral";
        sources = globals.networking.lan.subnets;
        tcpPorts = [ ports.http ];
      };
    })
  ];
}
