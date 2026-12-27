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
    netbird.enable = lib.mkOption {
      description = "Netbird client";
      default = true;
      type = lib.types.bool;
    };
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
    (lib.mkIf (config.local.networking.netbird.enable) {
      age.secrets."netbird_setup_key.age".file = "${secrets}/netbird_setup_key.age";
      networking.firewall.trustedInterfaces = [
        "wt0"
      ];
      services.netbird = {
        enable = true;
        clients.default = {
          config.DNSLabels = [ "*.${globals.hostName}" ];
          environment.NB_MANAGEMENT_URL = "https://netbird.${globals.domains.primary}";
          login = {
            enable = true;
            setupKeyFile = config.age.secrets."netbird_setup_key.age".path;
          };
        };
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
