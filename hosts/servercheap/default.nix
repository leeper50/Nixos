{ globals, ... }:
{
  imports = [
    ../../configs/nixos
    ../../configs/nixos/homelab/fluxer.nix
    ../../configs/nixos/homelab/gatus.nix
    ../../configs/nixos/homelab/headscale.nix
    ../../configs/nixos/homelab/kanidm.nix
    ../../configs/nixos/homelab/murmur.nix
    ../../configs/nixos/homelab/netbird.nix
    ../../configs/nixos/homelab/proxies.nix
    ../../configs/nixos/homelab/tuwunel.nix
    ./hardware-configuration.nix
  ];
  local = {
    caddy = {
      domain = globals.domains.primary;
      enable = true;
    };
    fluxer = {
      enable = true;
      nodeIP = globals.networking.lan.hosts.servercheap.ipv4;
    };
    gatus.enable = true;
    geoip = {
      enable = true;
      exemptTCPPorts = [
        80
        443
      ];
      exemptUDPPorts = [
        443
        3478
        51820
      ];
    };
    headscale.enable = true;
    kanidm.enable = true;
    murmur = {
      enable = true;
      name = "Freedom General";
      tls.enable = true;
    };
    netbird.enable = true;
    proxies = {
      i2p = {
        enable = false;
        enableIPv6 = true;
        port = 59230;
      };
      microsocks.enable = true;
    };
    tuwunel.enable = true;
  };
  networking = {
    defaultGateway = {
      address = "65.75.202.1";
      interface = "ens3";
    };
    defaultGateway6 = {
      address = "2606:cc0:11:2300::1";
      interface = "ens3";
    };
    interfaces.ens3 = {
      ipv4.addresses = [
        {
          address = globals.networking.lan.hosts.servercheap.ipv4;
          prefixLength = 25;
        }
      ];
      ipv6.addresses = [
        {
          address = globals.networking.lan.hosts.servercheap.ipv6;
          prefixLength = 64;
        }
      ];
    };
  };
  system.stateVersion = "25.11";
  virtualisation.podman.autoPrune.enable = true;
}
