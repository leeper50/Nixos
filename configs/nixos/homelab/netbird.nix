{
  config,
  globals,
  lib,
  localLib,
  secrets,
  ...
}:
let
  cfg = config.local.netbird;
  pass = config.age.secrets;
  netbirdDomain = "netbird.${config.local.caddy.domain}";
  kanidmUrl = "https://login.${config.local.kanidm.domain}";
  relayPort = 33080;
  stunPort = 3478;
  relayAddress = "rels://${netbirdDomain}:443";
  relaySecret._secret = pass."netbird_relay_auth_secret.age".path;
in
{
  options.local.netbird = {
    enable = lib.mkEnableOption "NetBird management, signal and relay servers with the dashboard";
  };
  config = lib.mkMerge [
    (lib.mkIf cfg.enable {
      assertions = [
        {
          assertion = config.local.kanidm.enable;
          message = "local.netbird needs local.kanidm as its OIDC provider.";
        }
      ];
      # Both are read as root: management runs as root and the relay loads
      # its secret through LoadCredential.
      age.secrets = {
        "netbird_data_store_encryption_key.age".file = "${secrets}/netbird_data_store_encryption_key.age";
        "netbird_relay_auth_secret.age".file = "${secrets}/netbird_relay_auth_secret.age";
      };
      local.homepage.services.NetBird = {
        category = "Access & Security";
        href = "https://${netbirdDomain}";
        icon = "sh-netbird.svg";
      };
      # The relay's built-in STUN server replaces coturn.
      networking.firewall = localLib.mkFirewallRules {
        service = "netbird-stun";
        sources = [
          "0.0.0.0/0"
          "::/0"
        ];
        udpPorts = [ stunPort ];
      };
      services.netbird.relay = {
        enable = true;
        authSecretFile = pass."netbird_relay_auth_secret.age".path;
        settings = {
          enable-stun = true;
          exposed-address = relayAddress;
          health-listen-address = "127.0.0.1:33081";
          listen-address = "127.0.0.1:${toString relayPort}";
          stun-ports = [ stunPort ];
        };
      };
      services.netbird.server = {
        enable = true;
        domain = netbirdDomain;
        dashboard.settings = {
          AUTH_AUTHORITY = "${kanidmUrl}/oauth2/openid/netbird";
          AUTH_REDIRECT_URI = "/peers";
          AUTH_SILENT_REDIRECT_URI = "/add-peers";
          AUTH_SUPPORTED_SCOPES = "openid profile email groups";
        };
        management = {
          dnsDomain = globals.domains.netbird;
          oidcConfigEndpoint = "${kanidmUrl}/oauth2/openid/netbird/.well-known/openid-configuration";
          singleAccountModeDomain = globals.domains.netbird;
          # Defaults to coturn's domain, which is not used here.
          turnDomain = netbirdDomain;
          turnPort = stunPort;
          settings = {
            DataStoreEncryptionKey._secret = pass."netbird_data_store_encryption_key.age".path;
            HttpConfig.AuthAudience = "netbird";
            PKCEAuthorizationFlow.ProviderConfig = {
              Audience = "netbird";
              AuthorizationEndpoint = "${kanidmUrl}/ui/oauth2";
              ClientID = "netbird";
              ClientSecret = "";
              RedirectURLs = [ "http://localhost:53000" ];
              Scope = "openid profile email groups";
              TokenEndpoint = "${kanidmUrl}/oauth2/token";
              UseIDToken = true;
            };
            Relay = {
              Addresses = [ relayAddress ];
              CredentialsTTL = "24h";
              Secret = relaySecret;
            };
            ReverseProxy.TrustedHTTPProxies = [
              "127.0.0.1/32"
              "::1/128"
            ];
            TURNConfig = {
              Secret = relaySecret;
              Turns = [ ];
            };
          };
        };
        # The default 9091 is Authelia's port.
        signal.metricsPort = 9093;
      };
      systemd.services.netbird-management = {
        after = [ "kanidm.service" ];
        wants = [ "kanidm.service" ];
      };
    })
    (lib.mkIf (cfg.enable && config.services.caddy.enable) {
      services.caddy.virtualHosts.${netbirdDomain} = {
        extraConfig =
          let
            management = "127.0.0.1:${toString config.services.netbird.server.management.port}";
            signal = "127.0.0.1:${toString config.services.netbird.server.signal.port}";
          in
          ''
            handle /relay* {
              reverse_proxy 127.0.0.1:${toString relayPort}
            }
            handle /signalexchange.SignalExchange/* {
              reverse_proxy h2c://${signal}
            }
            handle /ws-proxy/signal* {
              reverse_proxy ${signal}
            }
            handle /api/* {
              reverse_proxy ${management}
            }
            handle /management.ManagementService/* {
              reverse_proxy h2c://${management}
            }
            handle /ws-proxy/management* {
              reverse_proxy ${management}
            }
            handle {
              root * ${config.services.netbird.server.dashboard.finalDrv}
              try_files {path} {path}.html {path}/ /index.html
              file_server
            }
          '';
        useACMEHost = config.local.caddy.domain;
      };
    })
  ];
}
