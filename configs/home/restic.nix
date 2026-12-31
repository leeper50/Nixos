{
  config,
  globals,
  lib,
  pkgs,
  secrets,
  ...
}:
let
  extraOptionsAttrs = {
    "walter" = [ "sftp.args='-i /home/walter/.ssh/id_ed25519'" ];
    "root" = [ "sftp.args='-i /etc/ssh/ssh_host_ed25519_key'" ];
  };
  b2EnvironmentFile = config.age.secrets."restic_b2_env.age".path;
  passwordFile = config.age.secrets."restic_password_file.age".path;
  rustfsEnvironmentFile = config.age.secrets."restic_rustfs_env.age".path;
  targetGenerators = {
    b2 =
      {
        name,
        common,
        location,
      }:
      {
        "${name}-b2" = common // {
          environmentFile = b2EnvironmentFile;
          pruneOpts = [ ];
          repository = "b2:dhp-backups:${location}";
          runCheck = false;
        };
        "${name}-b2-prune" = common // {
          environmentFile = b2EnvironmentFile;
          paths = [ ];
          repository = "b2:dhp-backups:${location}";
          timerConfig.OnCalendar = "Sun *-*-* 15:00:00"; # weekly
        };
      };
    nas =
      {
        name,
        common,
        location,
      }:
      {
        "${name}-nas" = common // {
          environmentFile = rustfsEnvironmentFile;
          repository =
            if config.services.netbird.enable then
              "s3:https://s3.lorkhan.${globals.domains.netbird}/dhp-backups/${location}"
            else
              "s3:https://s3.lorkhan.${globals.domains.primary}/dhp-backups/${location}";
        };
      };
  };
  targetNames = lib.attrNames targetGenerators;
  targetSecrets = {
    b2 = "restic_b2_env.age";
    nas = "restic_rustfs_env.age";
  };
  usedTargets = lib.unique (
    lib.concatMap (backup: backup.targets) (lib.attrValues config.local.restic.backups)
  );
in
{
  options.local.restic = {
    enable = lib.mkOption {
      default = true;
      type = lib.types.bool;
    };
    backups = lib.mkOption {
      default = { };
      type = lib.types.attrsOf (
        lib.types.submodule {
          options = {
            exclude = lib.mkOption {
              default = [ ];
              type = lib.types.listOf lib.types.str;
            };
            paths = lib.mkOption {
              default = [ ];
              type = lib.types.listOf lib.types.str;
            };
            targets = lib.mkOption {
              default = targetNames;
              type = lib.types.listOf (lib.types.enum targetNames);
              description = "Backup targets this share should back up to. Defaults to all targets; hosts can restrict to a subset.";
            };
            user = lib.mkOption {
              default = "walter";
              type = lib.types.str;
            };
          };
        }
      );
    };
  };
  config =
    let
      owner = if config.local.users.walter.enable then "walter" else "root";
      nasBackups = lib.attrNames (
        lib.filterAttrs (_: backup: lib.elem "nas" backup.targets) config.local.restic.backups
      );
    in
    {
      assertions = [
        {
          assertion = nasBackups == [ ] || config.local.lan.enable || config.services.netbird.enable;
          message = "local.restic.backups [${lib.concatStringsSep ", " nasBackups}] use the nas target, must be local or use netbird.";
        }
      ];
      age.secrets =
        lib.genAttrs
          (
            lib.optional (config.local.restic.backups != { }) "restic_password_file.age"
            ++ lib.attrVals (lib.filter (target: targetSecrets ? ${target}) usedTargets) targetSecrets
          )
          (name: {
            file = "${secrets}/${name}";
            group = owner;
            inherit owner;
          });
      services.restic.backups = lib.concatMapAttrs (
        name: backup:
        let
          common = {
            backupPrepareCommand = "${lib.getExe pkgs.restic} unlock";
            backupCleanupCommand = ''
              if [ "$SERVICE_RESULT" = "success" ]; then
                ${lib.getExe pkgs.restic} stats --mode raw-data
              fi
            '';
            exclude = backup.exclude;
            extraBackupArgs = [
              "--pack-size"
              "64"
            ];
            extraOptions = if extraOptionsAttrs ? ${backup.user} then extraOptionsAttrs.${backup.user} else [ ];
            initialize = true;
            passwordFile = passwordFile;
            paths = backup.paths;
            pruneOpts = [
              "--keep-daily 7"
            ];
            timerConfig.OnCalendar = "*-*-* 13:00:00"; # 1pm Daily
            user = backup.user;
          };
          location = globals.hostName + "/" + name;
        in
        lib.mergeAttrsList (
          map (target: targetGenerators.${target} { inherit name common location; }) backup.targets
        )
      ) config.local.restic.backups;
    };
}
