{
  config,
  globals,
  lib,
  localLib,
  ...
}:
let
  dns-lists = import ../lib/dns-lists.nix;
  groupByCategory = f: lists: lib.zipAttrsWith (_: lib.id) (map (l: { ${l.category} = f l; }) lists);
  allowlists = groupByCategory (
    l: lib.concatMapStrings (domain: "*.${domain}\n") l.domains
  ) dns-lists.allowlists;
  denylists = groupByCategory (l: l.url.blocky or l.url) dns-lists.blocklists;
  customDNSMapping = lib.mapAttrs (
    _: ips: lib.concatStringsSep "," ips
  ) globals.networking.lan.dns_records;
  dnsSources = globals.networking.lan.subnets ++ globals.networking.docker.subnets;
in
{
  options.local.blocky.enable = lib.mkEnableOption "blocky";
  config = lib.mkMerge [
    (lib.mkIf config.local.blocky.enable {
      assertions = map (category: {
        assertion = denylists ? ${category};
        message = "dns-lists.nix: allowlist category '${category}' has no matching blocklist.";
      }) (lib.attrNames allowlists);
      networking.firewall = localLib.mkFirewallRules {
        service = "blocky";
        sources = dnsSources;
        tcpPorts = [ 53 ];
        udpPorts = [ 53 ];
      };
      services = {
        blocky = {
          enable = true;
          enableConfigCheck = true;
          settings = {
            blocking = {
              inherit allowlists denylists;
              clientGroupsBlock.default = lib.attrNames denylists;
              blockType = "zeroIp";
              blockTTL = "1m";
              loading = {
                refreshPeriod = "6h";
                downloads = {
                  timeout = "60s";
                  attempts = 5;
                  cooldown = "10s";
                };
                strategy = "fast";
                maxErrorsPerSource = 5;
              };
            };
            bootstrapDns = globals.networking.nameservers.public;
            caching = {
              prefetching = true;
              prefetchExpires = "24h";
              prefetchThreshold = 2;
            };
            customDNS = {
              mapping = customDNSMapping;
              filterUnmappedTypes = false;
            };
            ports.dns = 53;
            queryLog.type = "none";
            upstreams = {
              groups.default = globals.networking.nameservers.doh;
              strategy = "parallel_best";
              timeout = "2s";
            };
          };
        };
        resolved.enable = false;
      };
    })
  ];
}
