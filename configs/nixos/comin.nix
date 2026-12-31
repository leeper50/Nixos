{
  comin,
  config,
  globals,
  lib,
  pkgs,
  secrets,
  ...
}:
let
  cfg = config.local.comin;
  hostName = config.networking.hostName;
  hasBtrfsRoot = (config.fileSystems."/".fsType or null) == "btrfs";
  hasBtrfsHome = (config.fileSystems."/home".fsType or null) == "btrfs";
  tokenPath = config.age.secrets."gotify_comin_token.age".path;
  url =
    if (!config.local.lan.enable && config.services.netbird.enable) then
      "https://g.lorkhan.${globals.domains.netbird}"
    else
      "https://g.dellhplaptop.xyz";

  # Usage: notify <title> <priority> <message>
  # Gotify notifier script; the token is the "comin" app's token.
  notify = pkgs.writeShellScript "comin-gotify-notify" ''
    printf 'header = "X-Gotify-Key: %s"\n' "$(tr -d '[:space:]' < ${tokenPath})" |
      ${lib.getExe pkgs.curl} -fsS -K - \
        --form-string "title=$1" --form-string "priority=$2" \
        --form-string "message=$3" \
        ${url}/message > /dev/null
  '';

  # comin's postDeploymentCommand: runs after every switch attempt. comin only
  # deploys generations that aren't already deployed, so unchanged hosts stay
  # quiet, and hosts whose system CI already built ("already built", which
  # skips the build) still report. Sends a low-priority notification when the
  # deployment finished as "done", and a high-priority one with the error
  # otherwise. Eval/build failures never reach this point.
  postDeploy = pkgs.writeShellScript "comin-post-deploy" ''
    if [ "$COMIN_STATUS" = "done" ]; then
      ${notify} "comin: ${hostName} deployed" 2 \
        "$COMIN_GIT_REF ''${COMIN_GIT_SHA:0:8}: $COMIN_GIT_MSG"
    else
      ${notify} "comin: ${hostName} deployment $COMIN_STATUS" 8 \
        "$COMIN_GIT_REF ''${COMIN_GIT_SHA:0:8}: $COMIN_GIT_MSG
    $COMIN_ERROR_MSG"
    fi
  '';

  # comin's postBuildCommand: runs after a build succeeds and before comin
  # switches to the new generation. Snapshots live under /.snapshots so they
  # aren't recursed into by btrfs when snapshotting /.
  preDeploySnapshot = pkgs.writeShellScript "comin-btrfs-snapshot" ''
    set -euo pipefail
    shopt -s nullglob

    if [ "''${COMIN_STATUS:-}" != "built" ] && [ "''${COMIN_STATUS:-}" != "already built" ]; then
      exit 0
    fi

    btrfs=${lib.getExe pkgs.btrfs-progs}
    stamp="$(${pkgs.coreutils}/bin/date +%Y%m%d-%H%M%S)-''${COMIN_GIT_SHA:0:8}"
    keep=${toString cfg.btrfsSnapshot.keep}

    mkdir -p -m 0700 /.snapshots

    snapshot_subvol() {
      local name="$1"
      local src="$2"
      local dir="/.snapshots/$name"
      mkdir -p "$dir"
      "$btrfs" subvolume snapshot -r "$src" "$dir/$stamp"

      local snaps=("$dir"/*)
      local count=''${#snaps[@]}
      if [ "$count" -gt "$keep" ]; then
        for old in "''${snaps[@]:0:$((count - keep))}"; do
          "$btrfs" subvolume delete "$old"
        done
      fi
    }

    snapshot_subvol root /
    ${lib.optionalString hasBtrfsHome "snapshot_subvol home /home"}
  '';

  # Run by the comin-gotify timer every 5 minutes: reads the
  # comin_last_{eval,build}_failed gauges from comin's metrics exporter and
  # sends a high-priority notification when one goes from 0 to 1. The last
  # value is kept in $STATE_DIRECTORY so a failure is only reported once.
  checkMetrics = pkgs.writeShellScript "comin-gotify-check" ''
    metrics=$(${lib.getExe pkgs.curl} -fsS http://127.0.0.1:${toString config.services.comin.exporter.port}/metrics) || exit 0
    for kind in eval build; do
      now=$(printf '%s\n' "$metrics" | ${lib.getExe pkgs.gawk} -v m="comin_last_''${kind}_failed" '$1 == m { print int($2) }')
      state="$STATE_DIRECTORY/$kind"
      prev=$(cat "$state" 2>/dev/null || echo 0)
      if [ "$now" = 1 ] && [ "$prev" != 1 ]; then
        ${notify} "comin: ${hostName} $kind failed" 8 \
          "Last $kind failed. See: journalctl -u comin -b"
      fi
      echo "''${now:-0}" > "$state"
    done
  '';
in
{
  imports = [ comin.nixosModules.comin ];
  options.local.comin = {
    btrfsSnapshot = {
      enable = lib.mkEnableOption "btrfs snapshots of / and /home before comin deploys" // {
        default = hasBtrfsRoot;
      };
      keep = lib.mkOption {
        default = 7;
        description = "Number of snapshots to keep per subvolume.";
        type = lib.types.ints.positive;
      };
    };
    enable = lib.mkEnableOption "comin GitOps agent";
    gotify.enable = lib.mkEnableOption "gotify notifications for comin deployments and failures" // {
      default = true;
    };
  };
  config = lib.mkIf cfg.enable (
    lib.mkMerge [
      {
        services.comin = {
          enable = true;
          package = comin.packages.${pkgs.stdenv.hostPlatform.system}.comin;
          remotes = [
            {
              name = "origin";
              url = "https://${globals.forgejo.netbirdDomain}/wleeper13/Nixos.git";
              branches.main.name = "main";
            }
          ];
        };
        # The flake's `secrets` input is a private repo on Forgejo, fetched over
        # SSH by root with this host's SSH key (a read-only deploy key there).
        systemd.services.comin.path = [ pkgs.git ];
        programs.ssh = {
          extraConfig = ''
            Match host ${globals.forgejo.domain} localuser root
              HostName ${globals.forgejo.netbirdDomain}
              IdentityFile /etc/ssh/ssh_host_ed25519_key
              IdentitiesOnly yes
              ConnectTimeout 5
          '';
          knownHosts.forgejo = {
            hostNames = map (domain: "[${domain}]:${toString globals.forgejo.sshPort}") [
              globals.forgejo.domain
              globals.forgejo.netbirdDomain
            ];
            publicKey = globals.forgejo.sshHostKey;
          };
        };
      }
      (lib.mkIf cfg.btrfsSnapshot.enable {
        services.comin.postBuildCommand = preDeploySnapshot;
      })
      (lib.mkIf cfg.gotify.enable {
        age.secrets."gotify_comin_token.age".file = "${secrets}/gotify_comin_token.age";
        services.comin.postDeploymentCommand = postDeploy;
        systemd.services.comin-gotify = {
          after = [ "comin.service" ];
          serviceConfig = {
            Type = "oneshot";
            ExecStart = checkMetrics;
            StateDirectory = "comin-gotify";
          };
        };
        systemd.timers.comin-gotify = {
          wantedBy = [ "timers.target" ];
          timerConfig = {
            OnBootSec = "5m";
            OnUnitActiveSec = "5m";
          };
        };
      })
    ]
  );
}
