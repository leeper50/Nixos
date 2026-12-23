/*
  Tuwunel Matrix homeserver (https://github.com/matrix-construct/tuwunel).

  User IDs live on the bare domain (@me:example.com) while the server runs at
  matrix.example.com: the bare domain's /.well-known/matrix/* delegates to it,
  so federation uses 443 and needs no 8448.

  Registration needs the token in the tuwunel_registration_token secret. The
  first account registered becomes the server admin.
*/
{
  config,
  lib,
  secrets,
  ...
}:
let
  cfg = config.local.tuwunel;
  tuwunel = config.services.matrix-tuwunel;
  domain = config.local.caddy.domain;
  matrixDomain = "matrix.${domain}";
  upstream = "127.0.0.1:${toString (lib.head tuwunel.settings.global.port)}";
in
{
  options.local.tuwunel = {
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
  ];
}
