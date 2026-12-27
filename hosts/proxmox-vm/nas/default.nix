{
  disko,
  globals,
  lib,
  pkgs,
  ...
}:
let
  hostIPv4 = globals.networking.lan.hosts.nas.ipv4;
in
{
  imports = [
    ../../../configs/nixos/homelab
    ../../../configs/nixos/syncthing.nix
    disko.nixosModules.disko
    (import ../vm-disk-config.nix {
      dataMountpoint = "/mnt/attic";
      dataFormat = "xfs";
      extraDisks.docker = {
        mountpoint = "/var/lib/docker";
        format = "xfs";
      };
    })
  ];
  environment.systemPackages = with pkgs; [
    nvtopPackages.intel
  ];
  fileSystems = {
    "/mnt/data" = {
      device = "/dev/disk/by-uuid/f7f51e6b-f23b-4aee-9498-6430dff7401e";
      fsType = "btrfs";
      options = [
        "degraded"
        "nofail"
        "noatime"
        "space_cache=v2"
      ];
    };
  };
  hardware.enableRedistributableFirmware = true;
  local = {
    # Homelab
    adguardhome.enable = true;
    attic.enable = true;
    aurral.enable = true;
    backrest.enable = true;
    bentopdf.enable = true;
    copyparty.enable = true;
    docker = {
      enable = true;
      komodo = {
        core.enable = true;
        coreIP = hostIPv4;
        periphery.enable = true;
      };
      swarm = {
        enable = true;
        labels = [
          "intel_gpu"
        ];
        manager = true;
        managerIP = hostIPv4;
      };
    };
    fail2ban.jails.traefik.enable = true;
    forgejo.server.enable = true;
    gatus.reporter.enable = true;
    geoip.enable = true;
    gotify.enable = true;
    homeassistant = {
      enable = true;
      mosquitto.enable = true;
      whisper.enable = true;
      zigbee2mqtt.enable = true;
      zwavejs.enable = true;
    };
    homepage.enable = true;
    jellyfin.enable = true;
    kavita.enable = true;
    mealie.enable = true;
    openclaw = {
      contextWindow = 262144;
      enable = true;
      model = "hf.co/unsloth/gemma-4-26B-A4B-it-GGUF:UD-IQ4_XS";
      repos.Nixos = "https://${globals.forgejo.domain}/wleeper13/Nixos.git";
      matrix = {
        allowFrom = [ "@bojenkins:${globals.domains.primary}" ];
        userId = "@openclaw:${globals.domains.primary}";
      };
      webSearchProvider = "duckduckgo";
    };
    packages.ai.ollama = {
      # Small model for Home Assistant and quick tasks, on the CPU.
      context_length = 8192;
      enable = true;
      host = "127.0.0.1";
      inhibitSleep = false;
    };
    paperless.enable = true;
    postgresql = {
      databases = [
        "forgejo"
        "freshrss"
        "mealie"
        "miniflux"
        "rxresume"
        "vaultwarden"
      ];
      enable = true;
    };
    redis = {
      databases = [
        "rxresume"
      ];
      enable = true;
    };
    renovate.enable = true;
    rustfs.enable = true;
    seerr.enable = true;
    vaultwarden.enable = true;
    yarr.enable = true;

    beszel = {
      agent.intelGpu = true;
      hub.enable = true;
    };
    caddy = {
      enable = true;
      extraDomains = [ "dellhplaptop.xyz" ];
      traefikProxy.enable = true;
    };
    lan.enable = true;
    restic.backups = {
      docker = {
        exclude = [
          "*cache*"
        ];
        paths = [
          "/etc/docker"
          "/var/lib/docker/volumes"
        ];
        user = "root";
      };
      postgresql = {
        paths = [ "/mnt/data/postgresql-backups" ];
        user = "root";
      };
    };
    syncthing = {
      enable = true;
      folder_type = "receiveonly";
    };
  };
  networking = {
    interfaces.ens18 = {
      ipv4.addresses = lib.mkAfter [
        {
          address = lib.head globals.networking.lan.dns;
          prefixLength = 8;
        }
      ];
      ipv6.addresses = lib.mkAfter [
        {
          address = lib.elemAt globals.networking.lan.dns 1;
          prefixLength = lib.toIntBase10 globals.networking.lan.ipv6.subnetMask;
        }
      ];
    };
  };
  services.btrfs.autoScrub = {
    enable = true;
    interval = "weekly";
    fileSystems = [ "/mnt/data" ];
  };
  services.ollama = {
    environmentVariables = {
      # Home assistant and openclaw each get a slot.
      OLLAMA_NUM_PARALLEL = "2";
      OLLAMA_KEEP_ALIVE = "-1";
      OLLAMA_MAX_LOADED_MODELS = "1";
    };
    loadModels = [ "qwen3:4b-instruct-2507-q4_K_M" ];
    package = pkgs.ollama;
  };
  systemd.services.syncthing.unitConfig.RequiresMountsFor = [ "/mnt/media" ];
  system.stateVersion = "25.11";
}
