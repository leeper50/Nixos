{
  disko,
  globals,
  lib,
  pkgs,
  ...
}:
let
  inherit (globals.networking) lan;
  hostIPv4 = lan.hosts.lorkhan.ipv4;
  lanInterface = "lan0";
in
{
  imports = [
    ../../configs/home/syncthing.nix
    ../../configs/nixos
    ../../configs/nixos/homelab
    ./disk-config.nix
    ./hardware-configuration.nix
    disko.nixosModules.disko
  ];
  boot = {
    kernel.sysctl = {
      "vm.swappiness" = 10;
      "vm.vfs_cache_pressure" = 500;
    };
    loader = {
      efi.canTouchEfiVariables = true;
      systemd-boot = {
        configurationLimit = 10;
        enable = true;
      };
    };
  };
  environment.systemPackages = with pkgs; [
    hdparm
    nvtopPackages.intel
  ];
  fileSystems = {
    "/mnt/data" = {
      device = "/dev/disk/by-uuid/f7f51e6b-f23b-4aee-9498-6430dff7401e";
      fsType = "btrfs";
      options = [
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
    forgejo = {
      runner = {
        enable = true;
        nixHost = true;
        uuid = "04f4e7b8-0cb7-4a22-82ce-d29e2be00bf5";
      };
      server.enable = true;
    };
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
        "mealie"
        "vaultwarden"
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
        paths = [ "/mnt/safe/postgresql-backups" ];
        user = "root";
      };
    };
    syncthing = {
      enable = true;
      folder_type = "receiveonly";
    };
  };
  networking = {
    defaultGateway6.interface = lanInterface;
    interfaces.${lanInterface} = {
      ipv4.addresses = [
        {
          address = hostIPv4;
          prefixLength = lib.toIntBase10 lan.ipv4.subnetMask;
        }
        {
          address = lib.head lan.dns;
          prefixLength = lib.toIntBase10 lan.ipv4.subnetMask;
        }
      ];
      ipv6.addresses = [
        {
          address = lan.hosts.lorkhan.ipv6;
          prefixLength = lib.toIntBase10 lan.ipv6.subnetMask;
        }
        {
          address = lib.elemAt lan.dns 1;
          prefixLength = lib.toIntBase10 lan.ipv6.subnetMask;
        }
      ];
    };
  };
  services.btrfs.autoScrub = {
    enable = true;
    interval = "monthly";
    fileSystems = [
      "/"
      "/mnt/data"
    ];
  };
  # Spin the 8 TB drives down after an hour idle (242 = 2 x 30 minutes).
  services.udev.extraRules = ''
    ACTION=="add|change", SUBSYSTEM=="block", KERNEL=="sd[a-z]", ENV{ID_MODEL}=="WDC_WD80EAZZ*", RUN+="${lib.getExe pkgs.hdparm} -S 242 /dev/%k"
  '';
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
  # Name the 10 GbE card by MAC
  systemd.network.links."10-lan" = {
    matchConfig.PermanentMACAddress = "98:b7:85:22:6e:68";
    linkConfig.Name = lanInterface;
  };
  system.stateVersion = "25.11";
}
