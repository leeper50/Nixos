{
  config,
  globals,
  lib,
  secrets,
  ...
}:
let
  coreDnsAddress = "127.0.0.55";
  coreDnsUpstreams = map (addr: if lib.hasInfix ":" addr then "[${addr}]" else addr) (
    globals.networking.lan.dns ++ globals.networking.nameservers.public
  );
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
        nameservers = lib.mkDefault globals.networking.nameservers.public;
        networkmanager.enable = true;
        nftables.enable = true;
      };
      services.resolved.enable = lib.mkDefault true;
    }
    (lib.mkIf (config.local.networking.tailscale.enable) {
      age.secrets."headscale_preauth_key.age".file = "${secrets}/headscale_preauth_key.age";
      networking.firewall.trustedInterfaces = [
        "tailscale0"
      ];
      services.tailscale = {
        authKeyFile = config.age.secrets."headscale_preauth_key.age".path;
        enable = true;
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
        nameservers =
          if config.services.resolved.enable then
            [ coreDnsAddress ]
          else
            globals.networking.lan.dns ++ globals.networking.nameservers.public;
      };
    })
    (lib.mkIf (config.local.lan.enable && config.services.resolved.enable) {
      services.coredns = {
        config = ''
          .:53 {
            bind ${coreDnsAddress}
            forward . ${lib.concatStringsSep " " coreDnsUpstreams} {
              policy sequential
              health_check 5s
            }
            errors
          }
        '';
        enable = true;
      };
    })
  ];
}
