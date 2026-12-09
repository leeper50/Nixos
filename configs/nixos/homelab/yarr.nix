{
  config,
  lib,
  localLib,
  ...
}:
let
  port = 9011;
in
{
  options.local.yarr = {
    enable = lib.mkEnableOption "yarr";
  };
  config = lib.mkMerge [
    (lib.mkIf config.local.yarr.enable {
      local.homepage.services."Yarr" = {
        category = "Personal";
        subDomain = "rss";
        icon = "sh-yarr.svg";
      };
      services.yarr = {
        enable = true;
        address = "127.0.0.1";
        inherit port;
      };
    })
    (lib.mkIf (config.local.yarr.enable && config.services.caddy.enable) {
      services.caddy.virtualHosts = localLib.mkCaddyVirtualHosts {
        rss = "reverse_proxy 127.0.0.1:${toString port}";
      };
    })
  ];
}
