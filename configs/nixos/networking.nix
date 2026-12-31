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
        # Bare old names (e.g. in database URLs) keep resolving to this host.
        hosts."127.0.0.2" = globals.hostAliases;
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
          # NetBird only reads these when a peer registers, so changing them
          # needs the peer deleted and registered again. The bare names keep
          # resolving when the peer is renamed in the dashboard.
          config.DNSLabels = [
            "*.${globals.hostName}"
          ]
          ++ lib.optionals (globals.hostAliases != [ ]) (
            [ globals.hostName ]
            ++ lib.concatMap (alias: [
              "*.${alias}"
              alias
            ]) globals.hostAliases
          );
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
