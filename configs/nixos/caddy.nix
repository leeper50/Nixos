{
  config,
  globals,
  lib,
  localLib,
  ...
}:
let
  localIps =
    globals.networking.lan.subnets
    ++ lib.optionals config.virtualisation.docker.enable globals.networking.docker.subnets;
  cfg = config.local.caddy;
in
{
  options.local.caddy = {
    domain = lib.mkOption {
      default = globals.domains.devicePrimary;
      type = lib.types.str;
    };
    enable = lib.mkEnableOption "caddy";
    provider = lib.mkOption {
      default = "cloudflare";
      type = lib.types.enum [
        "cloudflare"
        "porkbun"
      ];
    };
    traefikProxy = {
      domains = lib.mkOption {
        default = [ "dellhplaptop.xyz" ];
        type = lib.types.listOf lib.types.str;
      };
      enable = lib.mkEnableOption ''
        Proxying legacy domains through Caddy to Traefik on the same host.
        Caddy owns 80/443, terminates TLS, and forwards matching domains over
        HTTPS to Traefik bound to localhost
      '';
      httpsPort = lib.mkOption {
        default = 8443;
        type = lib.types.port;
      };
      provider = lib.mkOption {
        default = "cloudflare";
        type = lib.types.enum [
          "cloudflare"
          "porkbun"
        ];
      };
    };
  };
  options.services.caddy.virtualHosts = lib.mkOption {
    type = lib.types.attrsOf (
      lib.types.submodule {
        config.extraConfig = lib.mkIf config.local.caddy.enable (lib.mkBefore "import hardening");
      }
    );
  };
  config = lib.mkMerge [
    (lib.mkIf config.local.caddy.enable {
      local = {
        acme = {
          certs = {
            ${cfg.domain} = {
              group = "caddy";
              provider = cfg.provider;
              wildcard = true;
            };
          }
          // lib.optionalAttrs cfg.traefikProxy.enable (
            lib.genAttrs cfg.traefikProxy.domains (_: {
              group = "caddy";
              provider = cfg.traefikProxy.provider;
              wildcard = true;
            })
          );
          enable = true;
        };
        fail2ban.jails.caddy.enable = true;
      };
      assertions = [
        {
          assertion = !cfg.traefikProxy.enable || config.virtualisation.docker.enable;
          message = "local.caddy.traefikProxy needs Traefik, which runs in Docker.";
        }
      ];
      networking.firewall = localLib.mkFirewallRules {
        service = "caddy";
        sources =
          if config.local.lan.enable && !cfg.traefikProxy.enable then
            globals.networking.lan.subnets
            ++ lib.optionals config.virtualisation.docker.enable globals.networking.docker.subnets
          else
            [
              "0.0.0.0/0"
              "::/0"
            ];
        tcpPorts = [
          80
          443
        ];
        udpPorts = [
          443
        ];
      };
      services = {
        caddy = {
          email = globals.primaryEmail;
          enable = true;
          enableReload = true;
          extraConfig = ''
            (hardening) {
              header {
                X-Content-Type-Options nosniff
                X-Frame-Options SAMEORIGIN
                Referrer-Policy strict-origin-when-cross-origin
                Permissions-Policy "camera=(), microphone=(), geolocation=()"
                Strict-Transport-Security "max-age=31536000; includeSubDomains"
                -Server
              }
            }
          ''
          + lib.optionalString config.local.lan.enable ''
            (local_ips) {
              @local_ips client_ip ${lib.strings.join " " localIps}
            }
            (friendly_ips) {
              @friendly_ips client_ip ${
                lib.strings.join " " (
                  localIps
                  ++ [
                    globals.networking.lan.hosts.racknerd.ipv4
                    globals.networking.lan.hosts.servercheap.ipv4
                    globals.networking.lan.hosts.servercheap.ipv6
                  ]
                )
              }
            }
          '';
          virtualHosts = lib.mkMerge [
            {
              "*.${cfg.domain}" = {
                extraConfig = "abort";
                serverAliases = [ cfg.domain ];
                useACMEHost = cfg.domain;
              };
              "w.${cfg.domain}" = {
                extraConfig = "reverse_proxy localhost:${toString config.services.whoami.port}";
                useACMEHost = cfg.domain;
              };
            }
            (lib.mkIf cfg.traefikProxy.enable (
              lib.listToAttrs (
                map (
                  domain:
                  lib.nameValuePair "*.${domain}" {
                    extraConfig = ''
                      reverse_proxy https://127.0.0.1:${toString cfg.traefikProxy.httpsPort} {
                        header_up Host {http.request.host}
                        transport http {
                          tls_server_name {http.request.host}
                        }
                      }
                    '';
                    serverAliases = [ domain ];
                    useACMEHost = domain;
                  }
                ) cfg.traefikProxy.domains
              )
            ))
            (lib.mkIf config.services.tailscale.enable {
              "*.${globals.domains.deviceTailnet}" = {
                extraConfig = "abort";
                serverAliases = [ globals.domains.deviceTailnet ];
                useACMEHost = globals.domains.deviceTailnet;
              };
              "w.${globals.domains.deviceTailnet}" = {
                extraConfig = "reverse_proxy localhost:${toString config.services.whoami.port}";
                useACMEHost = globals.domains.deviceTailnet;
              };
            })
            (lib.mkIf config.services.zerotierone.enable {
              "*.${globals.domains.deviceZerotier}" = {
                extraConfig = "abort";
                serverAliases = [ globals.domains.deviceZerotier ];
                useACMEHost = globals.domains.deviceZerotier;
              };
              "w.${globals.domains.deviceZerotier}" = {
                extraConfig = "reverse_proxy localhost:${toString config.services.whoami.port}";
                useACMEHost = globals.domains.deviceZerotier;
              };
            })
          ];
        };
        whoami.enable = true;
      };
    })
  ];
}
