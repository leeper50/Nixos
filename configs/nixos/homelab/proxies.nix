{ lib, config, ... }:
{
  options.local.proxies = {
    microsocks.enable = lib.mkEnableOption "microsocks SOCKS5 proxy";
  };
  config = lib.mkMerge [
    (lib.mkIf config.local.proxies.microsocks.enable {
      services.microsocks = {
        enable = true;
        ip = "0.0.0.0"; # Block access with firewall & acls
      };
    })
  ];
}
