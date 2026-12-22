{
  lib,
  hostName,
  keys,
}:
let
  domains = rec {
    deviceNetbird = "${hostName}.${netbird}";
    devicePrimary = "${hostName}.${primary}";
    deviceTailnet = "${hostName}.${tailnet}";
    deviceZerotier = "${hostName}.${zerotier}";
    netbird = "nb.${primary}";
    primary = "dellhp.party";
    tailnet = "ts.${primary}";
    zerotier = "zt.${primary}";
  };
  mkHostRecords =
    domain:
    lib.mapAttrs' (
      n: v:
      lib.nameValuePair "${n}.${domain}" (
        lib.filter (a: a != null) [
          v.ipv4
          v.ipv6
        ]
      )
    );
in
{
  age = {
    # Age key on system
    hostIdentity = "/etc/age/host.key";
    # Relative to the home directory.
    userIdentity = ".config/age/key.txt";
  };
  attic = {
    publicKey = "homelab:RZqMHktrUvp6ig42m8tNe4+WtQv9TR5NB9Vyskzkm7E=";
    url = "https://attic.nas.${domains.netbird}/homelab";
  };
  inherit domains;
  # Forgejo's built-in SSH server, which serves the private secrets repo.
  forgejo = {
    domain = "fj.dellhplaptop.xyz";
    # The same Forgejo through the nas's netbird Caddy, reachable without WAN.
    netbirdDomain = "fj.nas.${domains.netbird}";
    sshHostKey = "ssh-rsa AAAAB3NzaC1yc2EAAAADAQABAAACAQChp3/x74IDn0WRd74au4WT8/EnfQcBFzb+HwQUS/AdSCSI54x3hSETFtwQHLIHEyOEFgkj6R6lDpd5Uj3FglWTRI4nFo+4deJhZP6rk9ekVNLTSwWyO2aXjKTxGpe12pmA4RvgOMQwHgmO6w1INrxKyk/na7GzjhAO4BiVAUaR2fsk+KNNYVwpaAzwXlWhc+dq9fflrVosRNMJvPA1lfGcEvChauMYwpCuvzfv5bDVQkzDJVw6967EEM657HswbF3zFbi72eI6kaB/CM+IYPSZVcbCFnJA7sdmL5JN43Gu8FjKHfunMzqyYQuCgtIzPt/AzsKPQPLej5ECLCGf0unFrI5Gf3zSIKABrEe81BPU0hAGIr9CP0lLS2ZiWRaDCX2nmHwsGl4123a3t/lhcyqr6aqVZKWe8hP/Nhlc/t05tqAsovJfpnrPiC6ufCNdlvSNsVU48L8z9y4XfaPAkdHO6KnxqdihGEOT61B78kJFjwaKmMcaw3HyF/BN6w8I0xsbOEKYsHOv9FW5xSsJ2LAki3GFay6iJsAKOC8ttkNRAphoBVwV9ngNEIUyUBspJWluVx7bD+EiVjh/vgdRwUqklogmF4Jf/Pdl2W59tw5ovXqW6nE01seRu6nooyn2OBbWlyH0C5Adn1N3Vi4M1Txc1bqWvvEGEFOWwnxlqx7luw==";
    sshPort = 2222;
  };
  fullName = "Walter Leeper";
  inherit hostName;
  # Public keys from the secrets repo: keys.age.<name> and keys.ssh.<name>.
  inherit keys;
  locale = "en_US.UTF-8";
  networking = rec {
    docker = rec {
      ipv4 = "172.30.0.0/16";
      ipv6 = "fd06:6a55:3bd2:ed3d::/64";
      fixedv6 = "fda3:db28:76bb:e314::/64";
      subnets = [
        ipv4
        ipv6
        fixedv6
      ];
    };
    lan = rec {
      dns = [
        "10.0.1.1"
        "${ipv6.prefix}::1:1"
      ];
      dns_records = {
        "19280085.xyz" = [
          "107.174.237.4"
        ];
        "buncha.men" = [
          "10.0.1.1"
          "${ipv6.prefix}::1:1"
        ];
        "dellhplaptop.xyz" = [
          "10.0.1.1"
          "${ipv6.prefix}::1:1"
        ];
        "tplinkwifi.net" = [
          "10.0.0.1"
          "${ipv6.prefix}:f2a7:31ff:fe94:abac"
        ];
        "${domains.primary}" = [
          "65.75.202.6"
          "2606:cc0:11:2351::1"
        ];
      }
      // mkHostRecords domains.primary hosts
      // mkHostRecords domains.tailnet tailscale.hosts
      // mkHostRecords domains.zerotier zerotier.hosts;
      hosts = {
        action-runner = {
          ipv4 = "10.0.0.34";
          ipv6 = "${ipv6.prefix}::34";
        };
        laptop = {
          ipv4 = "10.0.0.71";
          ipv6 = "${ipv6.prefix}:73b7:bc38:4b1c:18ba";
        };
        nas = {
          ipv4 = "10.0.0.52";
          ipv6 = "${ipv6.prefix}::52";
        };
        racknerd = {
          ipv4 = "107.174.237.4";
          ipv6 = null;
        };
        ser8 = {
          ipv4 = "10.0.0.30";
          ipv6 = "${ipv6.prefix}::30";
        };
        servercheap = {
          ipv4 = "65.75.202.6";
          ipv6 = "2606:cc0:11:2351::1";
        };
        workstation = {
          ipv4 = "10.0.0.31";
          ipv6 = "${ipv6.prefix}::31";
          mac = "9c:6b:00:d4:b3:59";
        };
      };
      ipv4 = rec {
        gateway = "10.0.0.1";
        subnet = "10.0.0.0/${subnetMask}";
        subnetMask = "8";
      };
      ipv6 = rec {
        gateway = "${prefix}:f2a7:31ff:fe94:abac";
        subnet = "${prefix}::/${subnetMask}";
        linkLocalSubnet = "fe80::/10";
        prefix = "2600:1702:58c1:9acf";
        subnetMask = "64";
      };
      subnets = [
        ipv4.subnet
        ipv6.subnet
      ];
      swarmNodes = [ "nas" ];
      swarmAddresses = lib.concatMap (
        node:
        lib.filter (a: a != null) [
          hosts.${node}.ipv4
          hosts.${node}.ipv6
        ]
      ) swarmNodes;
    };
    netbird = rec {
      ipv4 = "100.96.0.0/11";
      ipv6 = "fd00:4e42::/32";
      subnet = [
        ipv4
        ipv6
      ];
    };
    nameservers = {
      quad9 = [
        "9.9.9.9"
        "149.112.112.112"
        "2620:fe::9"
        "2620:fe::fe"
      ];
    };
    tailscale = rec {
      hosts = {
        action-runner = {
          ipv4 = "100.64.0.3";
          ipv6 = "fd7a:115c:a1e0::3";
        };
        laptop = {
          ipv4 = "100.64.0.4";
          ipv6 = "fd7a:115c:a1e0::4";
        };
        nas = {
          ipv4 = "100.64.0.2";
          ipv6 = "fd7a:115c:a1e0::2";
        };
        racknerd = {
          ipv4 = "100.64.0.5";
          ipv6 = "fd7a:115c:a1e0::5";
        };
        ser8 = {
          ipv4 = "100.64.0.7";
          ipv6 = "fd7a:115c:a1e0::7";
        };
        servercheap = {
          ipv4 = "100.64.0.1";
          ipv6 = "fd7a:115c:a1e0::1";
        };
        workstation = {
          ipv4 = "100.64.0.6";
          ipv6 = "fd7a:115c:a1e0::6";
        };
      };
      ipv4 = "100.64.0.0/11";
      ipv6 = "fd7a:115c:a1e0::/48";
      subnet = [
        ipv4
        ipv6
      ];
    };
    zerotier = rec {
      hosts = {
        action-runner = {
          ipv4 = "10.121.15.127";
          ipv6 = "fd8e:9cd4:42e:4173:99:9351:9ab5:ead7";
        };
        laptop = {
          ipv4 = "10.121.15.42";
          ipv6 = "fd8e:9cd4:42e:4173:99:9378:f83c:6c47";
        };
        nas = {
          ipv4 = "10.121.15.99";
          ipv6 = "fd8e:9cd4:42e:4173:99:9348:3f08:a07a";
        };
        racknerd = {
          ipv4 = "10.121.15.128";
          ipv6 = "fd8e:9cd4:42e:4173:99:938c:c84e:83d2";
        };
        ser8 = {
          ipv4 = "10.121.15.236";
          ipv6 = "fd8e:9cd4:42e:4173:99:9399:9e6:8929";
        };
        servercheap = {
          ipv4 = "10.121.15.107";
          ipv6 = "fd8e:9cd4:42e:4173:99:938e:9cd4:42e";
        };
        workstation = {
          ipv4 = "10.121.15.97";
          ipv6 = "fd8e:9cd4:42e:4173:99:935e:196b:b6bd";
        };
      };
      ipv4 = "10.121.15.0/24";
      ipv6 = "fd8e:9cd4:042e:4173:0099:9300::/88";
      subnet = [
        ipv4
        ipv6
      ];
    };
  };
  primaryEmail = "wleeper@mailbox.org";
  sshPort = 34146;
  timeZone = "America/Chicago";
}
