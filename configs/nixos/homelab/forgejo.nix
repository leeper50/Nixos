{
  config,
  globals,
  lib,
  localLib,
  pkgs,
  secrets,
  ...
}:
let
  pass = config.age.secrets;
  httpAddr = "0.0.0.0";
  forgejoDomain = "fj.dellhplaptop.xyz";
  ports = {
    http = 3002;
    # Traefik 2222 -> Forgejo 2223
    ssh = 2222;
    sshListen = 2223;
  };
  proxySources = globals.networking.lan.swarmAddresses ++ globals.networking.docker.subnets;
in
{
  options.local.forgejo = {
    runner = {
      enable = lib.mkEnableOption "forgejo runner";
      nixHost = lib.mkEnableOption ''
        a `nix:host` label that runs jobs directly on the host, using its nix
        daemon, store and network instead of a container
      '';
      token = lib.mkOption {
        type = lib.types.str;
        default = "";
      };
      uuid = lib.mkOption {
        type = lib.types.str;
        default = "";
      };
    };
    server.enable = lib.mkEnableOption "forgejo server";
  };
  config = lib.mkMerge [
    {
      assertions = [
        {
          assertion = !(config.local.forgejo.runner.enable && config.local.forgejo.runner.uuid == "");
          message = "Must set local.forgejo.runner.uuid when using forgejo runner.";
        }
      ];
    }
    (lib.mkIf config.local.forgejo.server.enable {
      age.secrets."forgejo_internal_token.age".file = "${secrets}/forgejo_internal_token.age";
      age.secrets."forgejo_lfs_jwt_secret.age".file = "${secrets}/forgejo_lfs_jwt_secret.age";
      age.secrets."forgejo_mailer_password.age".file = "${secrets}/forgejo_mailer_password.age";
      age.secrets."forgejo_secret_key.age".file = "${secrets}/forgejo_secret_key.age";
      age.secrets."postgresql_forgejo.age".file = "${secrets}/postgresql_forgejo.age";
      local.homepage.services.Forgejo = {
        category = "Development";
        subDomain = "fj";
        icon = "sh-forgejo.svg";
      };
      local.restic.backups.services = {
        exclude = [
          "/var/lib/forgejo/data/queues"
          "/var/lib/forgejo/data/repo-archive"
          "/var/lib/forgejo/log"
        ];
        paths = [ "/var/lib/forgejo" ];
        user = "root";
      };
      networking.firewall = lib.mkMerge [
        (localLib.mkFirewallRules {
          service = "forgejo-ssh";
          sources = proxySources;
          tcpPorts = [ ports.sshListen ];
        })
        (localLib.mkFirewallRules {
          service = "forgejo-web";
          sources = [
            "0.0.0.0"
            "::/0"
          ]
          ++ proxySources;
          tcpPorts = [ ports.http ];
        })
      ];
      services.forgejo = {
        database = {
          createDatabase = false;
          host = globals.networking.lan.hosts.nas.ipv4;
          name = "forgejo";
          passwordFile = pass."postgresql_forgejo.age".path;
          type = "postgres";
          user = "forgejo";
        };
        enable = true;
        group = "forgejo";
        lfs.enable = true;
        package = pkgs.forgejo;
        secrets = {
          mailer.PASSWD = pass."forgejo_mailer_password.age".path;
          security = {
            INTERNAL_TOKEN = lib.mkForce pass."forgejo_internal_token.age".path;
            SECRET_KEY = lib.mkForce pass."forgejo_secret_key.age".path;
          };
          server.LFS_JWT_SECRET = lib.mkForce pass."forgejo_lfs_jwt_secret.age".path;
        };
        settings = {
          DEFAULT = {
            APP_NAME = "Forgejo";
            APP_SLOGAN = "Beyond coding. We Forge.";
          };
          "cron.update_checker".ENABLED = false;
          database.SSL_MODE = "disable";
          mailer = {
            ENABLED = true;
            FROM = ''"Walter" <${globals.primaryEmail}>'';
            PROTOCOL = "smtp+starttls";
            SMTP_ADDR = "smtp.mailbox.org";
            SMTP_PORT = 587;
            SUBJECT_PREFIX = "[git] ";
            USER = globals.primaryEmail;
          };
          migrations.ALLOW_LOCALNETWORKS = true;
          "repository.pull-request".DEFAULT_MERGE_STYLE = "merge";
          "repository.signing".DEFAULT_TRUST_MODEL = "committer";
          security = {
            PASSWORD_HASH_ALGO = "pbkdf2_hi";
            REVERSE_PROXY_LIMIT = 1;
            REVERSE_PROXY_TRUSTED_PROXIES = lib.concatStringsSep "," proxySources;
          };
          server = {
            BUILTIN_SSH_SERVER_USER = "git";
            DOMAIN = forgejoDomain;
            HTTP_ADDR = httpAddr;
            HTTP_PORT = ports.http;
            OFFLINE_MODE = true;
            ROOT_URL = "https://${forgejoDomain}/";
            SSH_DOMAIN = forgejoDomain;
            SSH_LISTEN_PORT = ports.sshListen;
            SSH_PORT = ports.ssh;
            SSH_SERVER_USE_PROXY_PROTOCOL = true;
            START_SSH_SERVER = true;
          };
          service = {
            ALLOW_ONLY_EXTERNAL_REGISTRATION = false;
            DEFAULT_ALLOW_CREATE_ORGANIZATION = true;
            DEFAULT_ENABLE_TIMETRACKING = true;
            DEFAULT_KEEP_EMAIL_PRIVATE = false;
            DISABLE_REGISTRATION = true;
            ENABLE_CAPTCHA = false;
            ENABLE_NOTIFY_MAIL = true;
            NO_REPLY_ADDRESS = "noreply.localhost";
            REGISTER_EMAIL_CONFIRM = true;
            REQUIRE_SIGNIN_VIEW = false;
          };
          session = {
            COOKIE_SECURE = true;
            PROVIDER = "file";
          };
        };
        stateDir = "/var/lib/forgejo";
        user = "forgejo";
      };
      users = {
        groups.forgejo.gid = 398;
        users.forgejo.uid = 398;
      };
    })
    (lib.mkIf (config.local.forgejo.server.enable && config.services.caddy.enable) {
      services.caddy.virtualHosts = localLib.mkCaddyVirtualHosts {
        fj = {
          extraConfig = "reverse_proxy ${httpAddr}:${toString ports.http}";
          ipFilter = null;
        };
      };
    })
    (lib.mkIf config.local.forgejo.runner.enable {
      age.secrets."forgejo_token_${globals.hostName}.age".file =
        "${secrets}/forgejo_token_${globals.hostName}.age";
      virtualisation.docker.enable = true;
      services.forgejo-runner.instances.${config.networking.hostName} = {
        enable = true;
        secrets.server.connections.default.token_url = pass."forgejo_token_${globals.hostName}.age".path;
        settings = {
          container = {
            docker_host = "automount";
            privileged = true;
          };
          runner = {
            capacity = 2;
            labels = [
              "docker:docker://data.forgejo.org/oci/node:20-bullseye"
              "ubuntu-latest:docker://docker.gitea.com/runner-images:ubuntu-latest"
              "ubuntu-22.04:docker://docker.gitea.com/runner-images:ubuntu-22.04"
              "ubuntu-20.04:docker://docker.gitea.com/runner-images:ubuntu-20.04"
            ]
            ++ lib.optional config.local.forgejo.runner.nixHost "nix:host";
          };
          server.connections.default = {
            url = "https://${forgejoDomain}/";
            inherit (config.local.forgejo.runner) uuid;
          };
        };
      };
    })
    (lib.mkIf (config.local.forgejo.runner.enable && config.local.forgejo.runner.nixHost) {
      services.forgejo-runner.instances."${config.networking.hostName}".hostPackages = with pkgs; [
        bash
        config.nix.package
        coreutils
        curl
        findutils
        gawk
        git
        gnugrep
        gnused
        gnutar
        gzip
        jq
        nodejs
        openssh
        wget
      ];
      # CI builds now land in this host's store; collect garbage during a
      # build once free space drops below min-free, up to max-free.
      nix.settings = {
        max-free = 20 * 1024 * 1024 * 1024;
        min-free = 5 * 1024 * 1024 * 1024;
      };
    })
  ];
}
