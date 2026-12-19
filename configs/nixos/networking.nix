{
  config,
  globals,
  lib,
  secrets,
  ...
}:
let
  ipToDomains = lib.zipAttrs (
    lib.concatLists (
      lib.mapAttrsToList (
        domain:
        map (ip: {
          ${ip} = domain;
        })
      ) globals.networking.lan.dns_records
    )
  );
in
{
  options.local.networking = {
    tailscale.enable = lib.mkOption {
      default = true;
      type = lib.types.bool;
    };
    zerotier.enable = lib.mkEnableOption "Zerotier Client";
  };
  config = lib.mkMerge [
    {
      networking = {
        firewall = {
          allowPing = true;
          enable = true;
        };
        nameservers = lib.mkDefault globals.networking.nameservers.quad9;
        networkmanager.enable = true;
        nftables.enable = true;
      };
      services.resolved = {
        enable = lib.mkDefault true;
        # Set DNS to Quad9 DoT by default on non-LAN networks.
        settings.Resolve = lib.mkIf (!config.local.lan.enable) {
          DNS = map (ip: "${ip}#dns.quad9.net") globals.networking.nameservers.quad9;
          DNSOverTLS = lib.mkDefault true;
        };
      };
    }
    (lib.mkIf (config.local.networking.tailscale.enable) {
      age.secrets."headscale_preauth_key.age".file = "${secrets}/headscale_preauth_key.age";
      networking.firewall.trustedInterfaces = [
        "tailscale0"
      ];
      services.tailscale = {
        authKeyFile = config.age.secrets."headscale_preauth_key.age".path;
        enable = true;
        extraSetFlags = [ "--netfilter-mode=off" ];
        extraUpFlags = [
          "--accept-dns=false"
          "--login-server=https://hd.${globals.domains.primary}"
        ];
      };
    })
    (lib.mkIf (config.local.networking.zerotier.enable) {
      networking.firewall.trustedInterfaces = [
        "zt+"
      ];
      services.zerotierone = {
        enable = true;
        joinNetworks = [ "8e9cd4042e417300" ];
      };
    })
    (lib.mkIf (config.local.lan.enable) {
      networking = {
        defaultGateway.address = globals.networking.lan.ipv4.gateway;
        defaultGateway6.address = globals.networking.lan.ipv6.gateway;
        hosts = ipToDomains;
        nameservers = globals.networking.lan.dns;
      };
    })
  ];
}
