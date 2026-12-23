/*
  Tuwunel Matrix homeserver (https://github.com/matrix-construct/tuwunel).

  User IDs live on the bare domain (@me:example.com) while the server runs at
  matrix.example.com: the bare domain's /.well-known/matrix/* delegates to it,
  so federation uses 443 and needs no 8448.

  Registration needs the token in the tuwunel_registration_token secret. The
  first account registered becomes the server admin.

  Calls (local.tuwunel.calls) run on a LiveKit SFU at livekit.example.com:
  tuwunel hands out its tokens, and clients find it through the well-known
  file. Element Call builds that cannot ask tuwunel for a token (such as the
  one in Element Desktop) get theirs from lk-jwt-service on the same host.
  Media goes straight to the SFU over UDP, or TCP where UDP is blocked.
*/
{
  config,
  lib,
  localLib,
  pkgs,
  secrets,
  ...
}:
let
  cfg = config.local.tuwunel;
  tuwunel = config.services.matrix-tuwunel;
  domain = config.local.caddy.domain;
  matrixDomain = "matrix.${domain}";
  upstream = "127.0.0.1:${toString (lib.head tuwunel.settings.global.port)}";
  livekit = config.services.livekit.settings;
  livekitDomain = "livekit.${domain}";
  livekitKey = "tuwunel";
  livekitKeys = "/run/livekit-keys";
in
{
  options.local.tuwunel = {
    calls.enable = lib.mkEnableOption "voice and video calls (MatrixRTC) through a LiveKit SFU";
    enable = lib.mkEnableOption ''
      Tuwunel Matrix homeserver, with IDs on local.caddy.domain (which can't
      change once accounts exist)
    '';
  };

  config = lib.mkMerge [
    (lib.mkIf cfg.enable {
      assertions = [
        {
          assertion = config.services.caddy.enable;
          message = "local.tuwunel needs Caddy, which serves its delegation files.";
        }
      ];
      age.secrets.tuwunel_registration_token = {
        file = "${secrets}/tuwunel_registration_token.age";
        inherit (tuwunel) group;
        owner = tuwunel.user;
      };
      # A new token doesn't change the unit, so switching wouldn't restart it.
      systemd.services.tuwunel.restartTriggers = [
        config.age.secrets.tuwunel_registration_token.file
      ];
      local.homepage.services.Matrix = {
        category = "Personal";
        href = "https://${matrixDomain}";
        icon = "sh-matrix.svg";
      };
      services.matrix-tuwunel = {
        enable = true;
        settings.global = {
          address = [ "127.0.0.1" ];
          # registration.enable in tuwunel 2.x, but the module always writes
          # this old name, and setting both refuses to start.
          allow_registration = true;
          registration.token_file = config.age.secrets.tuwunel_registration_token.path;
          server_name = domain;
          well_known = {
            client = "https://${matrixDomain}";
            server = "${matrixDomain}:443";
          };
        };
      };
      services.caddy.virtualHosts = {
        ${matrixDomain} = {
          extraConfig = "reverse_proxy ${upstream}";
          useACMEHost = domain;
        };
        # The bare domain is an alias of the catch-all vhost, which aborts
        # everything else.
        "*.${domain}".extraConfig = ''
          @matrixWellKnown {
            host ${domain}
            path /.well-known/matrix/*
          }
          handle @matrixWellKnown {
            reverse_proxy ${upstream}
          }
        '';
      };
    })
    (lib.mkIf (cfg.enable && cfg.calls.enable) {
      age.secrets.livekit_secret.file = "${secrets}/livekit_secret.age";
      networking.firewall = localLib.mkFirewallRules {
        service = "livekit";
        sources = [
          "0.0.0.0/0"
          "::/0"
        ];
        tcpPorts = [ livekit.rtc.tcp_port ];
        udpPorts = [ "${toString livekit.rtc.port_range_start}-${toString livekit.rtc.port_range_end}" ];
      };
      services.caddy.virtualHosts.${livekitDomain} = {
        extraConfig = ''
          @jwt path /sfu/get /get_token /delegate_delayed_leave
          reverse_proxy @jwt 127.0.0.1:${toString config.services.lk-jwt-service.port}
          reverse_proxy 127.0.0.1:${toString livekit.port}
        '';
        useACMEHost = domain;
      };
      services.lk-jwt-service = {
        enable = true;
        keyFile = "${livekitKeys}/livekit.yaml";
        livekitUrl = "wss://${livekitDomain}";
        port = 8081;
      };
      services.livekit = {
        enable = true;
        keyFile = "${livekitKeys}/livekit.yaml";
        settings = {
          rtc = {
            port_range_end = 50100;
            port_range_start = 50000;
            tcp_port = 7881;
          };
          webhook = {
            api_key = livekitKey;
            urls = [ "http://${upstream}/_tuwunel/livekit/webhook" ];
          };
        };
      };
      services.matrix-tuwunel = {
        environmentFile = "${livekitKeys}/tuwunel.env";
        settings.global = {
          livekit = {
            api_key = livekitKey;
            url = "wss://${livekitDomain}";
          };
          # Element Call ignores the `m.livekit` transport tuwunel advertises
          # for `livekit` (MISSING_MATRIX_RTC_TRANSPORT); a `livekit` entry with
          # only a url still sends clients to tuwunel for their token.
          well_known = {
            # Advertised last, for clients that need lk-jwt-service.
            livekit_url = "https://${livekitDomain}";
            rtc_transports = [
              {
                type = "livekit";
                url = "wss://${livekitDomain}";
              }
            ];
          };
        };
      };
      systemd.services = {
        livekit-keys = {
          description = "Write the LiveKit secret for LiveKit and tuwunel";
          path = [ pkgs.coreutils ];
          restartTriggers = [ config.age.secrets.livekit_secret.file ];
          script = ''
            secret=$(tr -d '[:space:]' < ${config.age.secrets.livekit_secret.path})
            umask 077
            printf '%s: %s\n' ${livekitKey} "$secret" > ${livekitKeys}/livekit.yaml
            printf 'TUWUNEL_LIVEKIT__API_SECRET=%s\n' "$secret" > ${livekitKeys}/tuwunel.env
          '';
          serviceConfig = {
            RemainAfterExit = true;
            RuntimeDirectory = baseNameOf livekitKeys;
            RuntimeDirectoryMode = "0700";
            Type = "oneshot";
          };
        };
        livekit = {
          after = [ "livekit-keys.service" ];
          requires = [ "livekit-keys.service" ];
          restartTriggers = [ config.age.secrets.livekit_secret.file ];
        };
        lk-jwt-service = {
          after = [ "livekit-keys.service" ];
          environment = {
            LIVEKIT_FULL_ACCESS_HOMESERVERS = domain;
            LIVEKIT_JWT_BIND = lib.mkForce "127.0.0.1:${toString config.services.lk-jwt-service.port}";
          };
          requires = [ "livekit-keys.service" ];
          restartTriggers = [ config.age.secrets.livekit_secret.file ];
        };
        tuwunel = {
          after = [ "livekit-keys.service" ];
          requires = [ "livekit-keys.service" ];
          restartTriggers = [ config.age.secrets.livekit_secret.file ];
        };
      };
    })
  ];
}
