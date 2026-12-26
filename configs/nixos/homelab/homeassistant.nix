{
  config,
  globals,
  lib,
  localLib,
  secrets,
  ...
}:
let
  cfg = config.local.homeassistant;
  ports = {
    homeassistant = 8123;
    mqtt = 1883;
    whisper = 10300;
    zigbee2mqtt = 8099;
    zwavejs = 8100;
    zwavejsWs = 8101;
  };
in
{
  options.local.homeassistant = {
    enable = lib.mkEnableOption "Home Assistant";
    mosquitto.enable = lib.mkEnableOption "the mosquitto MQTT broker";
    zigbee2mqtt = {
      adapter = lib.mkOption {
        default = "zstack";
        description = "Zigbee adapter type (zstack for TI chips, ember for Silicon Labs).";
        type = lib.types.enum [
          "deconz"
          "ember"
          "zboss"
          "zigate"
          "zoh"
          "zstack"
        ];
      };
      enable = lib.mkEnableOption "zigbee2mqtt";
      serialPort = lib.mkOption {
        default = "/dev/serial/by-id/usb-ITead_Sonoff_Zigbee_3.0_USB_Dongle_Plus_0c001b4aa9e7ec11a0a97a60e89bdf6f-if00-port0";
        description = "Zigbee adapter, by its /dev/serial/by-id path.";
        type = lib.types.str;
      };
      network = {
        channel = lib.mkOption {
          default = 20;
          type = lib.types.ints.between 11 26;
        };
        extPanId = lib.mkOption {
          default = [
            195
            189
            251
            23
            158
            174
            134
            176
          ];
          type = lib.types.listOf lib.types.ints.u8;
        };
        panId = lib.mkOption {
          default = 22682;
          type = lib.types.ints.u16;
        };
      };
    };
    whisper = {
      enable = lib.mkEnableOption "the Wyoming faster-whisper speech-to-text server";
      language = lib.mkOption {
        default = "en";
        description = "Language to transcribe.";
        type = lib.types.str;
      };
      model = lib.mkOption {
        default = "auto";
        description = "Speech-to-text model; auto picks one based on the language.";
        example = "small-int8";
        type = lib.types.str;
      };
    };
    zwavejs = {
      enable = lib.mkEnableOption "zwavejs";
      serialPort = lib.mkOption {
        default = "/dev/serial/by-id/usb-Nabu_Casa_ZWA-2_80B54EE0B894-if00";
        description = "Zwave adapter, by its /dev/serial/by-id path.";
        type = lib.types.str;
      };
    };
  };
  config = lib.mkMerge [
    (lib.mkIf cfg.enable {
      local.homepage.services."Home Assistant" = {
        category = "Smart Home";
        subDomain = "ha";
        icon = "sh-home-assistant.svg";
      };
      local.restic.backups.services = {
        exclude = [
          "/etc/docker/homeassistant/home-assistant.log*"
          "/etc/docker/homeassistant/backups"
        ];
        paths = [ "/etc/docker/homeassistant" ];
        user = "root";
      };
      systemd.services.docker-homeassistant = {
        after =
          lib.optional cfg.mosquitto.enable "mosquitto.service"
          ++ lib.optional cfg.zigbee2mqtt.enable "zigbee2mqtt.service"
          ++ lib.optional cfg.whisper.enable "wyoming-faster-whisper-homeassistant.service"
          ++ lib.optional cfg.zwavejs.enable "zwave-js-ui.service";
        wants =
          lib.optional cfg.mosquitto.enable "mosquitto.service"
          ++ lib.optional cfg.zigbee2mqtt.enable "zigbee2mqtt.service"
          ++ lib.optional cfg.whisper.enable "wyoming-faster-whisper-homeassistant.service"
          ++ lib.optional cfg.zwavejs.enable "zwave-js-ui.service";
      };
      virtualisation.oci-containers = {
        backend = "docker";
        containers.homeassistant = {
          extraOptions = [
            "--network=host"
            "--health-cmd=curl -fsS -o /dev/null http://localhost:${toString ports.homeassistant}/manifest.json"
            "--health-interval=30s"
            "--health-retries=3"
            "--health-start-period=120s"
            "--health-timeout=10s"
          ];
          # renovate: datasource=docker
          image = "ghcr.io/home-assistant/home-assistant:2026.12.3@sha256:fa89e5dd48140095bf5294949a4c8fdf5fd1bcf25bd2ef5b94638a68a140bbae";
          volumes = [
            "/etc/docker/homeassistant:/config"
            "/etc/localtime:/etc/localtime:ro"
          ];
        };
      };
    })
    (lib.mkIf (cfg.enable && config.services.caddy.enable) {
      services.caddy.virtualHosts = localLib.mkCaddyVirtualHosts {
        ha = "reverse_proxy 127.0.0.1:${toString ports.homeassistant}";
      };
    })
    (lib.mkIf cfg.mosquitto.enable {
      local.restic.backups.services = {
        paths = [ "/var/lib/mosquitto" ];
        user = "root";
      };
      networking.firewall = localLib.mkFirewallRules {
        service = "mosquitto";
        sources = globals.networking.docker.subnets;
        tcpPorts = [ ports.mqtt ];
      };
      services.mosquitto = {
        enable = true;
        listeners = [
          {
            acl = [ "topic readwrite #" ];
            omitPasswordAuth = true;
            port = ports.mqtt;
            settings.allow_anonymous = true;
          }
        ];
      };
    })
    (lib.mkIf cfg.zigbee2mqtt.enable {
      age.secrets."zigbee2mqtt_secret.age" = {
        file = "${secrets}/zigbee2mqtt_secret.age";
        owner = "zigbee2mqtt";
      };
      local.homepage.services.Zigbee2MQTT = {
        category = "Smart Home";
        subDomain = "zb";
        icon = "sh-zigbee2mqtt.svg";
      };
      local.restic.backups.services = {
        exclude = [ "/var/lib/zigbee2mqtt/log" ];
        paths = [ "/var/lib/zigbee2mqtt" ];
        user = "root";
      };
      services.zigbee2mqtt = {
        enable = true;
        settings = {
          advanced = {
            channel = cfg.zigbee2mqtt.network.channel;
            ext_pan_id = cfg.zigbee2mqtt.network.extPanId;
            log_output = [ "console" ];
            network_key = "!secret network_key";
            pan_id = cfg.zigbee2mqtt.network.panId;
          };
          frontend = {
            enabled = true;
            host = "127.0.0.1";
            port = ports.zigbee2mqtt;
          };
          homeassistant.enabled = true;
          serial = {
            inherit (cfg.zigbee2mqtt) adapter;
            port = cfg.zigbee2mqtt.serialPort;
          };
          # The module rewrites configuration.yaml on every start; without a
          # version Zigbee2MQTT re-runs its settings migrations each time.
          version = 5;
        };
      };
      systemd = {
        services.zigbee2mqtt = lib.mkIf cfg.mosquitto.enable {
          after = [ "mosquitto.service" ];
          requires = [ "mosquitto.service" ];
        };
        tmpfiles.rules = [
          "L+ /var/lib/zigbee2mqtt/secret.yaml - - - - ${config.age.secrets."zigbee2mqtt_secret.age".path}"
        ];
      };
    })
    (lib.mkIf (cfg.zigbee2mqtt.enable && config.services.caddy.enable) {
      services.caddy.virtualHosts = localLib.mkCaddyVirtualHosts {
        zb = "reverse_proxy 127.0.0.1:${toString ports.zigbee2mqtt}";
      };
    })
    (lib.mkIf cfg.whisper.enable {
      services.wyoming.faster-whisper.servers.homeassistant = {
        enable = true;
        inherit (cfg.whisper) language model;
        uri = "tcp://127.0.0.1:${toString ports.whisper}";
        zeroconf.enable = false;
      };
    })
    (lib.mkIf cfg.zwavejs.enable {
      age.secrets."zwavejs_environment.age".file = "${secrets}/zwavejs_environment.age";
      local.homepage.services.Zwave = {
        category = "Smart Home";
        subDomain = "zw";
        icon = "sh-z-wave-js-ui.svg";
      };
      local.restic.backups.services = {
        exclude = [ "/var/lib/zwave-js-ui/logs" ];
        paths = [ "/var/lib/zwave-js-ui" ];
        user = "root";
      };
      services.zwave-js-ui = {
        enable = true;
        inherit (cfg.zwavejs) serialPort;
        settings = {
          HOST = "127.0.0.1";
          PORT = "${toString ports.zwavejs}";
        };
      };
      systemd.services.zwave-js-ui.serviceConfig.EnvironmentFile = [
        config.age.secrets."zwavejs_environment.age".path
      ];
    })
    (lib.mkIf (cfg.zwavejs.enable && config.services.caddy.enable) {
      services.zwave-js-ui.settings.TRUST_PROXY = "loopback";
      services.caddy.virtualHosts = localLib.mkCaddyVirtualHosts {
        zw = ''
          handle_path /ws* {
            reverse_proxy 127.0.0.1:${toString ports.zwavejsWs}
          }
          handle {
            reverse_proxy 127.0.0.1:${toString ports.zwavejs}
          }
        '';
      };
    })
  ];
}
