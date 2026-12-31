/*
  Fluxer self-hosted chat and VoIP platform (https://github.com/fluxerapp/fluxer).

  Runs the all-in-one container (`ghcr.io/fluxerapp/fluxer`) under Podman in
  proxy mode behind Caddy. Its database (bundled PostgreSQL), uploads, search
  index and keys all live in `/var/lib/fluxer`.

  Voice and video use the bundled LiveKit, whose media ports bypass Caddy and
  must be reachable directly. LiveKit tells clients its own port numbers, so the
  host and container ports must match: changing `ports.rtcTcp`/`ports.rtcUdp`
  changes both.
*/
{
  config,
  globals,
  lib,
  localLib,
  secrets,
  ...
}:
let
  cfg = config.local.fluxer;
  containerService = "${config.virtualisation.oci-containers.backend}-fluxer";
  dataDir = "/var/lib/fluxer";
  # Gateway of Podman's default network, where resolved also listens so the
  # container gets the host's split DNS (NetBird names such as s3.lorkhan.nb.*).
  podmanGateway = "10.88.0.1";
in
{
  options.local.fluxer = {
    domain = lib.mkOption {
      default = "${cfg.subDomain}.${config.local.caddy.domain}";
      defaultText = lib.literalExpression ''"''${subDomain}.''${config.local.caddy.domain}"'';
      description = "Public domain name for Fluxer (sets FLUXER_DOMAIN).";
      type = lib.types.str;
    };
    enable = lib.mkEnableOption "Fluxer chat and VoIP platform";
    nodeIP = lib.mkOption {
      default = null;
      description = ''
        Public IPv4 address LiveKit advertises for media. When null, LiveKit
        discovers it through STUN.
      '';
      type = lib.types.nullOr lib.types.str;
    };
    ports = {
      http = lib.mkOption {
        default = 8083;
        description = "Host port, on 127.0.0.1, that Caddy proxies to.";
        type = lib.types.port;
      };
      rtcTcp = lib.mkOption {
        default = 7881;
        description = "TCP port for voice/video media (host and container).";
        type = lib.types.port;
      };
      rtcUdp = lib.mkOption {
        default = 7882;
        description = "UDP port for voice/video media (host and container).";
        type = lib.types.port;
      };
    };
    subDomain = lib.mkOption {
      default = "chat";
      description = "Subdomain served by Caddy and linked on Homepage.";
      type = lib.types.str;
    };
  };

  config = lib.mkMerge [
    (lib.mkIf cfg.enable {
      assertions = [
        {
          assertion = config.services.caddy.enable;
          message = "local.fluxer needs Caddy, which terminates TLS in front of it.";
        }
      ];
      age.secrets."fluxer_env.age".file = "${secrets}/fluxer_env.age";

      local.homepage.services.Fluxer = {
        category = "Personal";
        icon = "sh-fluxer.svg";
        inherit (cfg) subDomain;
      };

      # The live PostgreSQL files aren't safe to copy mid-write; restore the
      # database from Fluxer's own dumps in ${dataDir}/backups instead.
      local.restic.backups.services = {
        exclude = [
          "${dataDir}/postgres"
          "${dataDir}/tmp"
        ];
        paths = [ dataDir ];
        user = "root";
      };

      networking.firewall = lib.mkMerge [
        (localLib.mkFirewallRules {
          service = "fluxer-rtc";
          sources = [
            "0.0.0.0/0"
            "::/0"
          ];
          tcpPorts = [ cfg.ports.rtcTcp ];
          udpPorts = [ cfg.ports.rtcUdp ];
        })
        (localLib.mkFirewallRules {
          service = "podman-dns";
          sources = [ "10.88.0.0/16" ];
          tcpPorts = [ 53 ];
          udpPorts = [ 53 ];
        })
      ];

      services.caddy.virtualHosts = localLib.mkCaddyVirtualHosts {
        ${cfg.subDomain} = {
          extraConfig = ''
            header Permissions-Policy "camera=(self), microphone=(self), display-capture=(self), geolocation=()"
            reverse_proxy 127.0.0.1:${toString cfg.ports.http}
          '';
          ipFilter = null;
        };
      };

      # Use podman gateway for correct netbird dns routing.
      services.resolved.settings.Resolve.DNSStubListenerExtra = podmanGateway;

      systemd.services.${containerService}.restartTriggers = [
        config.age.secrets."fluxer_env.age".file
      ];
      systemd.tmpfiles.rules = [
        "d ${dataDir} 0750 65532 65532 -"
      ];

      virtualisation = {
        oci-containers = {
          backend = lib.mkDefault "podman";
          containers.fluxer = {
            environment = {
              FLUXER_DOMAIN = cfg.domain;
              FLUXER_EDGE_MODE = "proxy";
              FLUXER_INSTALL_METHOD = "docker";
              FLUXER_LIVEKIT_TCP_PORT = toString cfg.ports.rtcTcp;
              FLUXER_LIVEKIT_UDP_PORT = toString cfg.ports.rtcUdp;
              TZ = globals.timeZone;
            }
            // lib.optionalAttrs (cfg.nodeIP != null) {
              FLUXER_LIVEKIT_NODE_IP = cfg.nodeIP;
              FLUXER_LIVEKIT_USE_EXTERNAL_IP = "false";
            };
            extraOptions = [ "--dns=${podmanGateway}" ];
            environmentFiles = [
              config.age.secrets."fluxer_env.age".path
            ];
            # renovate: datasource=docker
            image = "ghcr.io/fluxerapp/fluxer:2026.1229.162338@sha256:78eb87fbfc9fdbf61e8054ea038c64f6b764ca24d5c09acef7c9214fd6feb648";
            ports = [
              "127.0.0.1:${toString cfg.ports.http}:8080/tcp"
              "${toString cfg.ports.rtcTcp}:${toString cfg.ports.rtcTcp}/tcp"
              "${toString cfg.ports.rtcUdp}:${toString cfg.ports.rtcUdp}/udp"
            ];
            volumes = [
              "${dataDir}:/var/lib/fluxer"
              "/etc/localtime:/etc/localtime:ro"
            ];
          };
        };
        podman.enable = true;
      };
    })
  ];
}
