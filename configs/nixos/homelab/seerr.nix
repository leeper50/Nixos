{
  config,
  globals,
  lib,
  localLib,
  ...
}:
let
  ports.http = 3007;
in
{
  options.local.seerr = {
    enable = lib.mkEnableOption "seerr media server";
  };
  config = lib.mkMerge [
    (lib.mkIf config.local.seerr.enable {
      local.homepage.services.Seerr = {
        category = "Media Consumption";
        subDomain = "se";
        icon = "sh-seerr.svg";
      };
      local.restic.backups.services = {
        exclude = [
          "${config.services.seerr.configDir}/_staging"
        ];
        paths = [ config.services.seerr.configDir ];
        user = "root";
      };
      services.seerr = {
        enable = true;
        port = ports.http;
      };
    })
    (lib.mkIf (config.local.seerr.enable && config.services.caddy.enable) {
      services.caddy.virtualHosts = localLib.mkCaddyVirtualHosts {
        se = "reverse_proxy 127.0.0.1:${toString ports.http}";
      };
    })
    (lib.mkIf (config.local.seerr.enable && !config.services.caddy.enable) {
      networking.firewall = localLib.mkFirewallRules {
        service = "seerr";
        sources = globals.networking.lan.subnets;
        tcpPorts = [ ports.http ];
      };
    })
  ];
}
