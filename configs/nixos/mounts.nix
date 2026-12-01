{
  config,
  globals,
  lib,
  pkgs,
  secrets,
  ...
}:
let
  cfg = config.local.mounts;
  nas = "nas.${if cfg.tailnet then globals.domains.tailnet else globals.domains.primary}";
  credentialsDir = "/run/smb-credentials";
  passwordSecret = user: "user_${user}_clear.age";
  common_options = [
    "_netdev"
    "noatime"
    "nofail"
    "rw"
  ]
  ++ lib.optionals cfg.tailnet [
    "x-systemd.after=tailscaled-autoconnect.service"
    "x-systemd.after=tailscaled.service"
  ]
  ++ (
    if cfg.autoMount then
      [
        "noauto"
        "x-systemd.automount"
        "x-systemd.idle-timeout=600"
      ]
    else
      [ "x-systemd.mount-timeout=30" ]
  );
  mountOptions = {
    nfs =
      _share:
      common_options
      ++ [
        "nconnect=4"
        "nfsvers=4.2"
        "retrans=2"
        "softerr"
        "timeo=600"
      ]
      ++ lib.optional (!cfg.autoMount) "retry=10000";
    cifs =
      share:
      common_options
      ++ [
        "actimeo=30"
        "credentials=${credentialsDir}/${share.user}"
        "dir_mode=0775"
        "file_mode=0664"
        "forcegid"
        "forceuid"
        "gid=${share.user}"
        "hard"
        "posix"
        "uid=${share.user}"
        "vers=3.1.1"
        "x-systemd.requires=smb-credentials-${share.user}.service"
      ]
      ++ lib.optional (!cfg.tailnet) "seal";
    sftp =
      share:
      common_options
      ++ [
        "allow_other"
        "auto_cache"
        "BatchMode=yes"
        "cache_timeout=20"
        "Cipher=aes128-gcm@openssh"
        "Compression=no"
        "default_permissions"
        "dir_cache=yes"
        "follow_symlinks"
        "IdentityFile=/home/${share.user}/.ssh/id_ed25519"
        "Port=${toString globals.sshPort}"
        "reconnect"
        "ServerAliveCountMax=3"
        "ServerAliveInterval=15"
        "StrictHostKeyChecking=accept-new"
        "UserKnownHostsFile=/home/${share.user}/.ssh/known_hosts"
      ];
  };
  fsTypes = {
    cifs = "cifs";
    nfs = "nfs";
    sftp = "fuse.sshfs";
  };
  shares = {
    media = {
      cifs = "//${nas}/Media";
      local = "/mnt/media";
      nfs = "${nas}:/mnt/data/Media";
      sftp = "${nas}:/mnt/data/Media";
    };
    walter = {
      cifs = "//${nas}/walter";
      local = "/home/walter/Nas";
      nfs = "${nas}:/mnt/data/home/walter";
      sftp = "${nas}:/mnt/data/home/walter";
    };
  };
  enabled = lib.filterAttrs (_: share: share.enable) cfg.shares;
  usesProtocol = protocol: lib.any (share: share.protocol == protocol) (lib.attrValues enabled);
  smbUsers = lib.unique (
    map (share: share.user) (lib.filter (share: share.protocol == "cifs") (lib.attrValues enabled))
  );
in
{
  options.local.mounts = {
    autoMount = lib.mkEnableOption "automount";
    shares = lib.mapAttrs (name: _: {
      enable = lib.mkEnableOption "the ${name} nas share";
      protocol = lib.mkOption {
        type = lib.types.enum [
          "cifs"
          "nfs"
          "sftp"
        ];
        default = "cifs";
        description = "Protocol used to mount the ${name} share.";
      };
      user = lib.mkOption {
        type = lib.types.enum (lib.attrNames config.local.users);
        default = "walter";
        description = "Nas user the ${name} share logs in as when mounted over samba or sftp.";
      };
    }) shares;
    tailnet = lib.mkEnableOption "mounting the nas over the tailnet, so the shares work off the lan";
  };
  config = lib.mkIf (config.local.lan.enable || cfg.tailnet) (
    lib.mkMerge [
      {
        assertions = [
          {
            assertion = cfg.tailnet -> config.services.tailscale.enable;
            message = "local.mounts.tailnet needs tailscale (local.networking.tailscale.enable).";
          }
        ];
      }
      {
        fileSystems = lib.mapAttrs' (
          name: share:
          lib.nameValuePair shares.${name}.local {
            device =
              if share.protocol == "sftp" then
                "${share.user}@${shares.${name}.sftp}"
              else
                shares.${name}.${share.protocol};
            fsType = fsTypes.${share.protocol};
            options = mountOptions.${share.protocol} share;
          }
        ) enabled;
      }
      (lib.mkIf (usesProtocol "nfs") {
        boot.supportedFilesystems = [ "nfs" ];
        environment.systemPackages = [ pkgs.nfs-utils ];
      })
      (lib.mkIf (usesProtocol "cifs") {
        age.secrets = lib.genAttrs (map passwordSecret smbUsers) (name: {
          file = "${secrets}/${name}";
        });
        boot.supportedFilesystems = [ "cifs" ];
        environment.systemPackages = [ pkgs.cifs-utils ];
        # Build per-user smb-credentials files from the
        # samba server's registered user passwords
        systemd.services = lib.listToAttrs (
          map (
            user:
            lib.nameValuePair "smb-credentials-${user}" {
              description = "Samba credentials for ${user}";
              serviceConfig = {
                RemainAfterExit = true;
                Type = "oneshot";
                UMask = "0077";
              };
              script = ''
                mkdir -p ${credentialsDir}
                printf 'username=%s\npassword=%s\n' ${user} "$(< ${
                  config.age.secrets.${passwordSecret user}.path
                })" > ${credentialsDir}/${user}
              '';
            }
          ) smbUsers
        );
      })
      (lib.mkIf (usesProtocol "sftp") {
        boot.supportedFilesystems = [ "fuse.sshfs" ];
        environment.systemPackages = [ pkgs.sshfs ];
        programs.fuse.userAllowOther = true;
        system.fsPackages = [ pkgs.sshfs ];
      })
    ]
  );
}
