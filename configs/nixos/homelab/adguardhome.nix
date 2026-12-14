# AdguardHome.yaml configuration - https://github.com/AdguardTeam/AdGuardHome/wiki/Configuration#configuration-file
{
  config,
  globals,
  lib,
  localLib,
  ...
}:
let
  logsSettings = {
    enabled = true;
    ignored = [
      "|dnstest.dellhplaptop.xyz^"
      "|.^"
    ];
    ignored_enabled = true;
    interval = "168h";
  };
  allowlists = [
    {
      # Twitter
      domains = [
        "x.com"
        "twitter.com"
      ];
    }
    {
      # Paramount Allowlists
      domains = [
        "googleads.g.doubleclick.net"
        "pubads.g.doubleclick.net"
      ];
      tag = "device_tv";
    }
  ];
  blocklists = [
    {
      # https://github.com/hagezi/dns-blocklists#pro
      name = "HaGeZi multi pro";
      url = "https://cdn.jsdelivr.net/gh/hagezi/dns-blocklists@latest/adblock/pro.txt";
    }
    {
      # https://github.com/DandelionSprout/adfilt/tree/master/Sensitive%20lists
      name = "Tabloids";
      url = "https://raw.githubusercontent.com/DandelionSprout/adfilt/refs/heads/master/Sensitive%20lists/TabloidRemover.txt";
    }
    {
      # https://github.com/antifa-n/pihole
      name = "Alt tech platforms";
      url = "https://raw.githubusercontent.com/antifa-n/pihole/master/blocklist-alttech.txt";
    }
    {
      # https://github.com/antifa-n/pihole
      name = "Populist";
      url = "https://raw.githubusercontent.com/antifa-n/pihole/master/blocklist-pop.txt";
    }
    {
      # https://github.com/antifa-n/pihole
      name = "Ethno nationalists";
      url = "https://raw.githubusercontent.com/antifa-n/pihole/master/blocklist.txt";
    }
    {
      # https://github.com/hagezi/dns-blocklists#gambling
      name = "HaGeZi gambling";
      url = "https://cdn.jsdelivr.net/gh/hagezi/dns-blocklists@latest/adblock/gambling.txt";
    }
    {
      # https://github.com/hagezi/dns-blocklists#nsfw
      name = "HaGeZi nsfw";
      url = "https://cdn.jsdelivr.net/gh/hagezi/dns-blocklists@latest/adblock/nsfw.txt";
    }
  ];
  filters = lib.imap1 (id: l: {
    enabled = true;
    inherit id;
    inherit (l) name url;
  }) blocklists;
  allowRules = lib.concatMap (
    l: map (domain: "@@||${domain}^" + lib.optionalString (l ? tag) "$ctag=${l.tag}") l.domains
  ) allowlists;
  dnsSources = globals.networking.lan.subnets ++ globals.networking.docker.subnets;
  rewrites = lib.concatLists (
    lib.mapAttrsToList (
      domain: answers:
      lib.concatMap (answer: [
        {
          inherit domain answer;
          enabled = true;
        }
        {
          domain = "*.${domain}";
          inherit answer;
          enabled = true;
        }
      ]) answers
    ) globals.networking.lan.dns_records
  );
  defaultClientSettings = {
    filtering_enabled = true;
    parental_enabled = false;
    safe_search.enabled = false;
    safebrowsing_enabled = false;
    upstreams = [ ];
    use_global_blocked_services = true;
    use_global_settings = true;
  };
  taggedClients = [
    {
      ids = [ "10.0.0.167" ];
      name = "Bedroom TV 1";
      tags = [ "device_tv" ];
    }
    {
      ids = [
        "10.0.0.213"
        "2600:1702:58c1:9acf:2caf:100f:e8cd:86d3"
        "2600:1702:58c1:9acf:f06e:4766:68f8:96ae"
        "2600:1702:58c1:9acf:cda7:35e4:827c:507a"
      ];
      name = "Den TV";
      tags = [ "device_tv" ];
    }
    {
      ids = [ "10.0.0.102" ];
      name = "Living Room TV";
      tags = [ "device_tv" ];
    }
    {
      ids = [
        "10.0.0.100"
        "2600:1702:58c1:9acf:17bc:ab1e:d339:8b1d"
        "2600:1702:58c1:9acf:8ab3:f0d8:32b3:6ede"
      ];
      name = "Master Bedroom TV";
      tags = [ "device_tv" ];
    }
  ];
in
{
  options.local.adguardhome = {
    enable = lib.mkEnableOption "adguardhome";
    ports.http = lib.mkOption { default = 3000; };
  };
  config = lib.mkMerge [
    (lib.mkIf (config.local.adguardhome.enable) {
      local.homepage.services."Adguard Home" = {
        category = "Monitoring & Metrics";
        subDomain = "dns";
        icon = "sh-adguard-home.svg";
      };
      networking.firewall = localLib.mkFirewallRules {
        service = "adguardhome";
        sources = dnsSources;
        tcpPorts = [ 53 ];
        udpPorts = [ 53 ];
      };
      services = {
        adguardhome = {
          enable = true;
          mutableSettings = false;
          openFirewall = false;
          settings = {
            clients.persistent = map (c: defaultClientSettings // c) taggedClients;
            dns = {
              anonymize_client_ip = true;
              bind_hosts = [ "0.0.0.0" ];
              bootstrap_dns = [
                "https://1.1.1.1/dns-query"
                "https://1.0.0.1/dns-query"
              ];
              cache_enabled = true;
              cache_optimistic = true;
              cache_size = 4194304;
              edns_client_subnet.enabled = false;
              enable_dnssec = true;
              fallback_dns = [
                "https://wikimedia-dns.org/dns-query"
              ];
              hostsfile_enabled = false;
              local_ptr_upstreams = [ globals.networking.lan.ipv4.gateway ];
              port = 53;
              ratelimit = 0;
              upstream_dns = map (
                ip: "https://${if lib.hasInfix ":" ip then "[${ip}]" else ip}/dns-query"
              ) globals.networking.nameservers.quad9;
              upstream_mode = "load_balance";
              upstream_timeout = "2s";
              use_http3_upstreams = true;
              use_private_ptr_resolvers = true;
            };
            filtering = {
              blocked_response_ttl = 60;
              blocking_mode = "null_ip";
              filtering_enabled = true;
              filters_update_interval = 6;
              parental_enabled = false;
              protection_enabled = true;
              rewrites_enabled = true;
              inherit rewrites;
              safe_search.enabled = false;
              safebrowsing_enabled = false;
            };
            inherit filters;
            http = {
              address = "0.0.0.0:${toString config.local.adguardhome.ports.http}";
              doh.insecure_enabled = true;
            };
            querylog = logsSettings // {
              file_enabled = true;
              size_memory = 1000;
            };
            statistics = logsSettings;
            tls.enabled = false;
            user_rules = allowRules;
          };
        };
        resolved.enable = false;
      };
    })
    # Serve dns-over-https through caddy.
    (lib.mkIf (config.local.adguardhome.enable && config.services.caddy.enable) {
      services.caddy.virtualHosts = localLib.mkCaddyVirtualHosts {
        dns = "reverse_proxy 127.0.0.1:${toString config.local.adguardhome.ports.http}";
      };
    })
  ];
}
