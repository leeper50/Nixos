{
  config,
  globals,
  lib,
  pkgs,
  secrets,
  ...
}:
let
  cfg = config.local.kanidm;
  pass = config.age.secrets;
  kanidmPort = 9443;
  certDir = "/var/lib/kanidm/certs";
  headscaleEnabled = config.services.headscale.enable;
  headplaneEnabled = config.services.headplane.enable;
  netbirdEnabled = config.local.netbird.enable or false;
  zerotierEnabled = config.local.zerotier.enable or false;
in
{
  options.local.kanidm = {
    domain = lib.mkOption {
      default = config.local.caddy.domain;
      type = lib.types.str;
    };
    enable = lib.mkEnableOption "Kanidm (OIDC provider) with declarative provisioning";
  };
  config = lib.mkMerge [
    (lib.mkIf cfg.enable {
      age.secrets = {
        "kanidm_admin_password.age" = {
          file = "${secrets}/kanidm_admin_password.age";
          owner = "kanidm";
        };
        "kanidm_idm_admin_password.age" = {
          file = "${secrets}/kanidm_idm_admin_password.age";
          owner = "kanidm";
        };
      };
      local.homepage.services.Kanidm = {
        category = "Access & Security";
        href = "https://login.${cfg.domain}";
        icon = "sh-kanidm.svg";
      };
      services.kanidm = {
        package = pkgs.kanidmWithSecretProvisioning_1_12;
        server = {
          enable = true;
          settings = {
            bindaddress = "127.0.0.1:${toString kanidmPort}";
            domain = "login.${cfg.domain}";
            http_client_address_info.x-forward-for = [ "127.0.0.1" ];
            origin = "https://login.${cfg.domain}";
            tls_chain = "${certDir}/cert.pem";
            tls_key = "${certDir}/key.pem";
          };
        };
        provision = {
          enable = true;
          adminPasswordFile = pass."kanidm_admin_password.age".path;
          idmAdminPasswordFile = pass."kanidm_idm_admin_password.age".path;
          groups.admins = { };
          persons.walter = {
            displayName = globals.fullName;
            groups = [ "admins" ];
            mailAddresses = [ globals.primaryEmail ];
          };
          systems.oauth2 =
            lib.optionalAttrs headscaleEnabled {
              headscale = {
                basicSecretFile = pass."headscale_oidc_client_secret.age".path;
                displayName = "Headscale";
                originLanding = "${config.services.headscale.settings.server_url}/admin";
                originUrl = [ "${config.services.headscale.settings.server_url}/oidc/callback" ];
                scopeMaps.admins = [
                  "openid"
                  "profile"
                  "email"
                  "groups"
                ];
              };
            }
            // lib.optionalAttrs headplaneEnabled {
              headplane = {
                basicSecretFile = pass."headplane_oidc_client_secret.age".path;
                displayName = "Headplane";
                originLanding = "${config.services.headplane.settings.server.base_url}/admin";
                originUrl = [ "${config.services.headplane.settings.server.base_url}/admin/oidc/callback" ];
                scopeMaps.admins = [
                  "openid"
                  "email"
                  "profile"
                ];
              };
            }
            // lib.optionalAttrs netbirdEnabled {
              # Public client: the dashboard and the CLI cannot keep a secret.
              netbird = {
                displayName = "NetBird";
                enableLocalhostRedirects = true;
                originLanding = "https://${config.services.netbird.server.domain}";
                originUrl = [
                  "https://${config.services.netbird.server.domain}/nb-auth"
                  "https://${config.services.netbird.server.domain}/nb-silent-auth"
                  "http://localhost:53000/"
                ];
                preferShortUsername = true;
                public = true;
                scopeMaps.admins = [
                  "openid"
                  "profile"
                  "email"
                  "groups"
                ];
              };
            }
            // lib.optionalAttrs zerotierEnabled {
              ztnet = {
                basicSecretFile = pass."ztnet_oidc_client_secret.age".path;
                displayName = "ZTNet";
                originLanding = "https://${config.local.zerotier.domain}";
                originUrl = [ "https://${config.local.zerotier.domain}/api/auth/callback/oauth" ];
                scopeMaps.admins = [
                  "openid"
                  "email"
                  "profile"
                ];
              };
            };
        };
      };

      # Kanidm's systemd unit mounts tls_chain/tls_key via BindReadOnlyPaths
      # before preStart runs, so generate them in a preceding oneshot unit.
      systemd.services.kanidm-certs = {
        description = "Prepare loopback TLS certificate for Kanidm";
        before = [ "kanidm.service" ];
        requiredBy = [ "kanidm.service" ];
        script = ''
          if [ ! -f "${certDir}/cert.pem" ] || [ ! -f "${certDir}/key.pem" ]; then
            mkdir -p "${certDir}"
            ${lib.getExe pkgs.openssl} req -x509 -newkey ec -pkeyopt ec_paramgen_curve:prime256v1 \
              -keyout "${certDir}/key.pem" -out "${certDir}/cert.pem" \
              -days 3650 -nodes -subj "/CN=login.${cfg.domain}" \
              -addext "subjectAltName=DNS:login.${cfg.domain},IP:127.0.0.1"
            chmod 0600 "${certDir}/key.pem"
          fi
        '';
        serviceConfig = {
          Group = "kanidm";
          StateDirectory = "kanidm";
          Type = "oneshot";
          User = "kanidm";
        };
      };
    })
    (lib.mkIf (cfg.enable && config.services.caddy.enable) {
      services.caddy.virtualHosts."login.${cfg.domain}" = {
        extraConfig = ''
          reverse_proxy https://127.0.0.1:${toString kanidmPort} {
            transport http {
              tls_insecure_skip_verify
            }
          }
        '';
        useACMEHost = cfg.domain;
      };
    })
  ];
}
