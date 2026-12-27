/*
  Drops new inbound connections from outside the allowed countries.

  Filters in prerouting, before Docker and Podman DNAT their published ports,
  which networking.firewall never sees. It only drops: anything it lets through
  still has to pass the normal firewall. Replies to outbound connections and
  mesh VPN traffic are always let through.
*/
{
  config,
  country-ip-blocks,
  globals,
  lib,
  ...
}:
let
  cfg = config.local.geoip;
  readBlocks =
    family:
    lib.concatMap (
      country:
      lib.filter (line: line != "" && !lib.hasPrefix "#" line) (
        lib.splitString "\n" (
          builtins.readFile "${country-ip-blocks}/country/${country}/${family}-aggregated.txt"
        )
      )
    ) cfg.countries;
  localSubnets =
    globals.networking.lan.subnets
    ++ globals.networking.docker.subnets
    ++ [ globals.networking.lan.ipv6.linkLocalSubnet ];
  isV6 = lib.hasInfix ":";
  mkSet = name: type: elements: ''
    set ${name} {
      type ${type}
      flags interval
      auto-merge
      elements = { ${lib.concatStringsSep ", " elements} }
    }
  '';
  exemptRule =
    protocol: ports:
    lib.optionalString (ports != [ ]) ''
      ${protocol} dport { ${lib.concatMapStringsSep ", " toString ports} } accept
    '';
in
{
  options.local.geoip = {
    enable = lib.mkEnableOption "dropping inbound connections from other countries";
    countries = lib.mkOption {
      default = [ "us" ];
      description = "Lowercase ISO 3166-1 alpha-2 codes of the countries to allow.";
      type = lib.types.nonEmptyListOf (lib.types.strMatching "[a-z]{2}");
    };
    exemptTCPPorts = lib.mkOption {
      default = [ ];
      description = "TCP ports to leave open to every country.";
      type = lib.types.listOf lib.types.port;
    };
    exemptUDPPorts = lib.mkOption {
      default = [ ];
      description = "UDP ports to leave open to every country.";
      type = lib.types.listOf lib.types.port;
    };
  };
  config = lib.mkMerge [
    (lib.mkIf cfg.enable {
      networking.nftables.tables.geoip = {
        family = "inet";
        content = ''
          ${mkSet "allowed4" "ipv4_addr" (readBlocks "ipv4")}
          ${mkSet "allowed6" "ipv6_addr" (readBlocks "ipv6")}
          ${mkSet "local4" "ipv4_addr" (lib.filter (s: !isV6 s) localSubnets)}
          ${mkSet "local6" "ipv6_addr" (lib.filter isV6 localSubnets)}
          chain prerouting {
            type filter hook prerouting priority -150; policy accept;
            ct state != new accept
            iifname { ${
              lib.concatMapStringsSep ", " (i: ''"${i}"'') (
                lib.unique ([ "lo" ] ++ config.networking.firewall.trustedInterfaces)
              )
            } } accept
            meta l4proto { icmp, icmpv6 } accept
            ip saddr @local4 accept
            ip6 saddr @local6 accept
            ${exemptRule "tcp" cfg.exemptTCPPorts}
            ${exemptRule "udp" cfg.exemptUDPPorts}
            ip saddr != @allowed4 counter drop
            ip6 saddr != @allowed6 counter drop
          }
        '';
      };
    })
  ];
}
