{
  config,
  globals,
  lib,
  localLib,
  secrets,
  ...
}:
let
  ports.http = 3005;
in
{
  options.local.kavita = {
    enable = lib.mkEnableOption "kavita book server";
  };
  config = lib.mkMerge [
    (lib.mkIf config.local.kavita.enable {
      age.secrets."kavita_token_key.age" = {
        file = "${secrets}/kavita_token_key.age";
        group = "kavita";
        mode = "0440";
      };
      local.homepage.services.Kavita = {
        category = "Media Consumption";
        subDomain = "kv";
        icon = "sh-kavita.svg";
      };
      local.restic.backups.services = {
        exclude = [
          "${config.services.kavita.dataDir}/.dotnet"
        ];
        paths = [ config.services.kavita.dataDir ];
        user = "root";
      };
      services.kavita = {
        enable = true;
        credentials = {
          token_key = config.age.secrets."kavita_token_key.age".path;
        };
        settings = {
          TokenKey = "@token_key@";
          Port = ports.http;
        };
      };
    })
    (lib.mkIf (config.local.kavita.enable && config.services.caddy.enable) {
      services.caddy.virtualHosts = localLib.mkCaddyVirtualHosts {
        kv = "reverse_proxy 127.0.0.1:${toString ports.http}";
      };
    })
    (lib.mkIf (config.local.kavita.enable && !config.services.caddy.enable) {
      networking.firewall = localLib.mkFirewallRules {
        service = "kavita";
        sources = globals.networking.lan.subnets;
        tcpPorts = [ ports.http ];
      };
    })
  ];
}
