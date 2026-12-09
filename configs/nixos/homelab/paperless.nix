{
  config,
  globals,
  lib,
  localLib,
  secrets,
  ...
}:
let
  ports.http = 3006;
in
{
  options.local.paperless = {
    enable = lib.mkEnableOption "paperless book server";
  };
  config = lib.mkMerge [
    (lib.mkIf config.local.paperless.enable {
      age.secrets = {
        "paperless_admin_password.age" = {
          file = "${secrets}/paperless_admin_password.age";
          group = "paperless";
          mode = "0440";
        };
      };
      local.homepage.services.Paperless = {
        category = "Personal";
        subDomain = "pl";
        icon = "sh-paperless-ngx.svg";
      };
      local.restic.backups.services = {
        exclude = [
          "${config.services.paperless.dataDir}/_staging"
        ];
        paths = [ config.services.paperless.dataDir ];
        user = "root";
      };
      services.paperless = {
        enable = true;
        domain = "pl.${config.local.caddy.domain}";
        passwordFile = config.age.secrets."paperless_admin_password.age".path;
        port = ports.http;
      };
    })
    (lib.mkIf (config.local.paperless.enable && config.services.caddy.enable) {
      services.caddy.virtualHosts = localLib.mkCaddyVirtualHosts {
        pl = "reverse_proxy 127.0.0.1:${toString ports.http}";
      };
    })
    (lib.mkIf (config.local.paperless.enable && !config.services.caddy.enable) {
      services.paperless.address = "0.0.0.0";
      networking.firewall = localLib.mkFirewallRules {
        service = "paperless";
        sources = globals.networking.lan.subnets;
        tcpPorts = [ ports.http ];
      };
    })
  ];
}
