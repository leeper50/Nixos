{
  config,
  globals,
  lib,
  localLib,
  pkgs,
  ...
}:
let
  ports = {
    discovery = 7359;
    http = 8096;
  };
in
{
  options.local.jellyfin = {
    enable = lib.mkEnableOption "jellyfin";
    publishedServerUrl = lib.mkOption {
      default = "https://jf.dellhplaptop.xyz";
      type = lib.types.str;
    };
  };
  config = lib.mkIf config.local.jellyfin.enable {
    hardware.graphics = {
      enable = true;
      extraPackages = with pkgs; [
        intel-compute-runtime
        intel-media-driver
        vpl-gpu-rt
      ];
    };
    local.homepage.services.Jellyfin = {
      category = "Media Consumption";
      subDomain = "jf";
      icon = "sh-jellyfin.svg";
    };
    local.restic.backups.services = {
      exclude = [
        "${config.services.jellyfin.dataDir}/data/trickplay"
        "${config.services.jellyfin.dataDir}/metadata"
      ];
      paths = [ config.services.jellyfin.dataDir ];
      user = "root";
    };
    networking.firewall = localLib.mkFirewallRules {
      service = "jellyfin";
      sources = globals.networking.lan.subnets;
      udpPorts = [ ports.discovery ];
    };
    services.caddy.virtualHosts = localLib.mkCaddyVirtualHosts {
      jf = "reverse_proxy 127.0.0.1:${toString ports.http}";
    };
    services.jellyfin = {
      enable = true;
      hardwareAcceleration = {
        device = "/dev/dri/renderD128";
        enable = true;
        type = "qsv";
      };
    };
    systemd.services.jellyfin.environment.JELLYFIN_PublishedServerUrl =
      config.local.jellyfin.publishedServerUrl;
    users.users.jellyfin.extraGroups = [
      "render"
      "video"
    ];
  };
}
