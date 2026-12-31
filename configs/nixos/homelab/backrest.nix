{
  config,
  lib,
  localLib,
  pkgs,
  secrets,
  self,
  ...
}:
let
  cfg = config.local.backrest;
  pass = config.age.secrets;
  port = 9898;
  stateDir = "/var/lib/backrest";
  configFile = "${stateDir}/config.json";

  # Collect every restic backup across NixOS hosts that targets the NAS (RustFS).
  allHostConfigs =
    lib.mapAttrs (_: system: system.config) (
      removeAttrs self.nixosConfigurations (lib.attrNames self.hostAliases)
    )
    // {
      ${config.networking.hostName} = config;
    };

  nasRepos = lib.concatLists (
    lib.mapAttrsToList (
      hostName: hostConfig:
      let
        backups = hostConfig.local.restic.backups or { };
        nasBackups = lib.filterAttrs (_: b: lib.elem "nas" b.targets) backups;
      in
      lib.mapAttrsToList (backupName: _: {
        guid = builtins.hashString "sha256" "${hostName}-${backupName}";
        id = "${hostName}-${backupName}";
        uri = "s3:http://127.0.0.1:9000/dhp-backups/${hostName}/${backupName}";
      }) nasBackups
    ) allHostConfigs
  );

  reposJson = pkgs.writeText "backrest-repos.json" (builtins.toJSON nasRepos);
in
{
  options.local.backrest = {
    enable = lib.mkEnableOption "Backrest web UI for browsing restic backups on the NAS";
  };

  config = lib.mkMerge [
    (lib.mkIf cfg.enable {
      age.secrets = {
        "restic_password_file.age".file = "${secrets}/restic_password_file.age";
        "restic_rustfs_env.age".file = "${secrets}/restic_rustfs_env.age";
      };

      local.homepage.services.Backrest = {
        category = "Access & Security";
        subDomain = "backrest";
        icon = "sh-backrest.svg";
      };

      users = {
        groups.backrest = { };
        users.backrest = {
          group = "backrest";
          home = stateDir;
          isSystemUser = true;
        };
      };

      systemd.services.backrest = {
        description = "Backrest restic web UI";
        after = [ "network.target" ] ++ lib.optional (config.local.rustfs.enable or false) "rustfs.service";
        wantedBy = [ "multi-user.target" ];
        wants = lib.optional (config.local.rustfs.enable or false) "rustfs.service";

        environment = {
          BACKREST_CONFIG = configFile;
          BACKREST_DATA = "${stateDir}/data";
          BACKREST_PORT = "127.0.0.1:${toString port}";
          BACKREST_RESTIC_COMMAND = lib.getExe pkgs.restic;
          XDG_CACHE_HOME = "/var/cache/backrest";
        };

        serviceConfig = {
          CacheDirectory = "backrest";
          CacheDirectoryMode = "0700";
          ExecStart = lib.getExe pkgs.backrest;
          ExecStartPre =
            "+"
            + pkgs.writeShellScript "backrest-sync-repos" ''
              set -euo pipefail
              umask 0077

              password=$(tr -d '\n' < "${pass."restic_password_file.age".path}")
              env_json=$(
                ${lib.getExe pkgs.gnugrep} -E '^AWS_[A-Za-z0-9_]+=' "${pass."restic_rustfs_env.age".path}" \
                  | ${lib.getExe pkgs.jq} -R -s 'split("\n") | map(select(length > 0))'
              )

              if [ -s "${configFile}" ]; then
                existing="${configFile}"
              else
                existing=$(mktemp)
                trap 'rm -f "$existing"' EXIT
                cat > "$existing" <<'EOF'
              {
                "modno": 1,
                "version": 4,
                "instance": "nas",
                "repos": [],
                "plans": []
              }
              EOF
              fi

              tmp="${configFile}.tmp"
              ${lib.getExe pkgs.jq} \
                --slurpfile desired "${reposJson}" \
                --arg password "$password" \
                --argjson env "$env_json" \
                '
                  .repos = (
                    (.repos // []) as $cur
                    | ($desired[0] | map(.id)) as $ids
                    | ($cur | map(select(.id as $id | ($ids | index($id)) == null)))
                      + ($desired[0] | map(
                          . as $d
                          | (($cur | map(select(.id == $d.id)) | .[0]) // {}) as $prev
                          | ($prev | del(.autoInitialize))
                          + {
                              guid: (if ($prev.guid // "") != "" then $prev.guid else $d.guid end),
                              id: $d.id,
                              uri: $d.uri,
                              password: $password,
                              env: $env
                            }
                        ))
                  )
                ' "$existing" > "$tmp"

              chown backrest:backrest "$tmp"
              chmod 0600 "$tmp"
              mv "$tmp" "${configFile}"
            '';
          Group = "backrest";
          Restart = "on-failure";
          RestartSec = "5s";
          StateDirectory = "backrest";
          StateDirectoryMode = "0700";
          User = "backrest";
        };
      };
    })

    (lib.mkIf (cfg.enable && config.services.caddy.enable) {
      services.caddy.virtualHosts = localLib.mkCaddyVirtualHosts {
        backrest = "reverse_proxy 127.0.0.1:${toString port}";
      };
    })
  ];
}
