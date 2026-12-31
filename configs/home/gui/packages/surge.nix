{
  config,
  globals,
  lib,
  pkgs,
  secrets,
  ...
}:
let
  authTokenFile = config.age.secrets."surge_auth_token.age".path;
  configHome = "/home/walter/.config";
  settingsFile = "${configHome}/surge/settings.toml";
  staticSettings = pkgs.writeText "surge-settings.toml" ''
    [network]
    proxy_url = "socks5://lorkhan.${globals.domains.primary}:1080"
    [extension]
  '';
  writeSurgeSettings = pkgs.writeShellApplication {
    name = "write-surge-settings";
    runtimeInputs = [ pkgs.coreutils ];
    text = ''
      mkdir -p "$(dirname "${settingsFile}")"

      token="$(tr -d '\n' <"${authTokenFile}")"

      tmp="$(mktemp "${settingsFile}.XXXXXX")"
      chmod 600 "$tmp"
      {
        cat "${staticSettings}"
        printf 'auth_token = "%s"\n' "$token"
      } >"$tmp"
      mv -f "$tmp" "${settingsFile}"
    '';
  };
  mkUserService =
    {
      description,
      serviceConfig,
      after ? [ ],
      requires ? [ ],
      wantedBy ? [ "default.target" ],
    }:
    {
      inherit
        after
        description
        requires
        serviceConfig
        wantedBy
        ;
      unitConfig.ConditionUser = "walter";
    };
in
{
  options.local.packages.surge = {
    enable = lib.mkEnableOption "surge";
  };
  config = lib.mkIf config.local.packages.surge.enable {
    age.secrets."surge_auth_token.age" = {
      file = "${secrets}/surge_auth_token.age";
      group = "walter";
      owner = "walter";
    };
    environment.systemPackages = [ pkgs.surge-downloader ];
    systemd.user.services = {
      surge-settings = mkUserService {
        description = "Render Surge settings.toml with the agenix auth token";
        serviceConfig = {
          ExecStart = lib.getExe writeSurgeSettings;
          RemainAfterExit = true;
          Type = "oneshot";
        };
      };
      surge-server = mkUserService {
        description = "Surge Downloader Daemon";
        after = [
          "network.target"
          "surge-settings.service"
        ];
        requires = [ "surge-settings.service" ];
        serviceConfig = {
          ExecStart = "${pkgs.surge-downloader}/bin/surge server";
          Restart = "on-failure";
          RestartSec = 5;
          Type = "simple";
        };
      };
    };
  };
}
