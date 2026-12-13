{
  config,
  lib,
  localLib,
  pkgs,
  secrets,
  ...
}:
let
  cfg = config.local.zerotier;
  pass = config.age.secrets;
  ztPort = 9993;
  ztnetPort = 3000;
  envDir = "/run/ztnet";
  envFile = "${envDir}/env";
  kanidmEnabled = config.local.kanidm.enable or false;
in
{
  options.local.zerotier = {
    domain = lib.mkOption {
      default = "zt.${config.local.caddy.domain}";
      type = lib.types.str;
    };
    enable = lib.mkEnableOption "ZeroTier network controller with ZTNet admin UI";
  };

  config = lib.mkMerge [
    (lib.mkIf cfg.enable {
      age.secrets = {
        "ztnet_nextauth_secret.age".file = "${secrets}/ztnet_nextauth_secret.age";
        "ztnet_postgresql_password.age".file = "${secrets}/ztnet_postgresql_password.age";
      }
      // lib.optionalAttrs kanidmEnabled {
        "ztnet_oidc_client_secret.age" = {
          file = "${secrets}/ztnet_oidc_client_secret.age";
          group = "kanidm";
          mode = "0440";
        };
      };

      local.homepage.services.Zerotier = {
        category = "Access & Security";
        href = "https://${cfg.domain}";
        icon = "sh-zerotier.svg";
      };

      networking.firewall = localLib.mkFirewallRules {
        service = "zerotier";
        sources = [
          "0.0.0.0/0"
          "::/0"
        ];
        udpPorts = [ ztPort ];
      };

      services = {
        postgresql = {
          enable = true;
          enableTCPIP = true;
          ensureDatabases = [ "ztnet" ];
          ensureUsers = [
            {
              ensureDBOwnership = true;
              name = "ztnet";
            }
          ];
          settings.listen_addresses = lib.mkDefault "127.0.0.1";
        };

        zerotierone = {
          enable = true;
          package = pkgs.zerotierone.overrideAttrs (old: {
            makeFlags = (old.makeFlags or [ ]) ++ [ "ZT_NONFREE=1" ];
          });
          port = ztPort;
        };
      };

      systemd.services = {
        ztnet-db-password = {
          description = "Set PostgreSQL password for the ztnet user";
          after = [ "postgresql.service" ];
          before = [ "podman-ztnet.service" ];
          requiredBy = [ "podman-ztnet.service" ];
          requires = [ "postgresql.service" ];
          script = ''
            pw=$(tr -d '\n' < "${pass."ztnet_postgresql_password.age".path}")
            ${lib.getExe' pkgs.util-linux "runuser"} -u postgres -- \
              ${lib.getExe' config.services.postgresql.package "psql"} -v ON_ERROR_STOP=1 \
              --set=pw="$pw" <<'EOF'
            ALTER USER ztnet WITH PASSWORD :'pw';
            EOF
          '';
          serviceConfig = {
            RemainAfterExit = true;
            Type = "oneshot";
          };
        };

        ztnet-env = {
          description = "Generate runtime environment file for ZTNet";
          after = [ "zerotierone.service" ];
          before = [ "podman-ztnet.service" ];
          requiredBy = [ "podman-ztnet.service" ];
          requires = [ "zerotierone.service" ];
          script = ''
            umask 0077
            for _ in $(seq 1 30); do
              [ -s /var/lib/zerotier-one/authtoken.secret ] && break
              sleep 1
            done
            nextauth_secret=$(tr -d '\n' < "${pass."ztnet_nextauth_secret.age".path}")
            pg_password=$(tr -d '\n' < "${pass."ztnet_postgresql_password.age".path}")
            zt_secret=$(tr -d '\n' < /var/lib/zerotier-one/authtoken.secret)

            cat > "${envFile}" <<EOF
            NEXTAUTH_SECRET=$nextauth_secret
            POSTGRES_PASSWORD=$pg_password
            DATABASE_URL=postgresql://ztnet:$pg_password@127.0.0.1:5432/ztnet?schema=public
            ZT_SECRET=$zt_secret
            EOF
            ${lib.optionalString kanidmEnabled ''
              oauth_secret=$(tr -d '\n' < "${pass."ztnet_oidc_client_secret.age".path}")
              printf 'OAUTH_SECRET=%s\n' "$oauth_secret" >> "${envFile}"
            ''}
          '';
          serviceConfig = {
            RemainAfterExit = true;
            RuntimeDirectory = baseNameOf envDir;
            RuntimeDirectoryMode = "0700";
            RuntimeDirectoryPreserve = "yes";
            Type = "oneshot";
          };
        };

        podman-ztnet = {
          after = [
            "postgresql.service"
            "zerotierone.service"
            "ztnet-db-password.service"
            "ztnet-env.service"
          ];
          requires = [
            "postgresql.service"
            "zerotierone.service"
            "ztnet-db-password.service"
            "ztnet-env.service"
          ];
        };
      };

      virtualisation = {
        oci-containers = {
          backend = lib.mkDefault "podman";
          containers.ztnet = {
            environment = {
              HOSTNAME = "127.0.0.1";
              NEXTAUTH_URL = "https://${cfg.domain}";
              PORT = toString ztnetPort;
              POSTGRES_DB = "ztnet";
              POSTGRES_HOST = "127.0.0.1";
              POSTGRES_PORT = "5432";
              POSTGRES_USER = "ztnet";
              ZT_ADDR = "http://127.0.0.1:${toString ztPort}";
            };
            environmentFiles = [ envFile ];
            extraOptions = [ "--network=host" ];
            image = "docker.io/sinamics/ztnet:latest";
            volumes = [ "/var/lib/zerotier-one:/var/lib/zerotier-one:ro" ];
          };
        };
        podman.enable = true;
      };
    })

    (lib.mkIf (cfg.enable && kanidmEnabled) {
      systemd.services.podman-ztnet = {
        after = [ "kanidm.service" ];
        wants = [ "kanidm.service" ];
      };
      virtualisation.oci-containers.containers.ztnet.environment = {
        OAUTH_ALLOW_NEW_USERS = "true";
        OAUTH_ID = "ztnet";
        OAUTH_WELLKNOWN = "https://login.${config.local.kanidm.domain}/oauth2/openid/ztnet/.well-known/openid-configuration";
      };
    })

    (lib.mkIf (cfg.enable && config.services.caddy.enable) {
      services.caddy.virtualHosts.${cfg.domain} = {
        extraConfig = "reverse_proxy 127.0.0.1:${toString ztnetPort}";
        useACMEHost = config.local.caddy.domain;
      };
    })
  ];
}
