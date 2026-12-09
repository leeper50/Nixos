{
  config,
  globals,
  lib,
  localLib,
  pkgs,
  ...
}:
let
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
          "${config.services.aurral.dataDir}/_staging"
          "${config.services.aurral.dataDir}/.cache"
        ];
        paths = [ config.services.aurral.dataDir ];
        user = "root";
      };
      services.aurral = {
        enable = true;
        environment = {
          DOWNLOAD_FOLDER = "/mnt/data/Media/Downloads";
          LIBRARY_FOLDER = "/mnt/data/Media/Music";
        };
        inherit (config.local.aurral) directories;
        plugins = with pkgs.aurralPlugins; [ metadata ];
        port = ports.http;
      };
    })
    (lib.mkIf (config.local.aurral.enable && config.services.caddy.enable) {
      services.aurral.environment = {
        TRUST_PROXY = "true";
      };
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
