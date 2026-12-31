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
  ports = lib.listToAttrs (
    lib.imap0 (i: name: lib.nameValuePair name (6379 + i)) config.local.redis.databases
  );
in
{
  options.local.redis = {
    enable = lib.mkEnableOption "redis";
    databases = lib.mkOption {
      default = [ ];
      type = lib.types.listOf lib.types.str;
      description = ''
        Names of redis-server instances to create. Each entry N gets its
        own instance on its own port (assigned sequentially in list order,
        starting at 6379 — reordering this list reassigns ports), reachable
        over the network only from swarm nodes, and requires an agenix
        secret named `redis_N.age` holding N's password, encrypted for
        `lorkhan` plus whichever swarm hosts need to connect.
      '';
    };
  };
  config = lib.mkIf config.local.redis.enable {
    age.secrets = lib.genAttrs (map (name: "redis_${name}.age") config.local.redis.databases) (name: {
      file = "${secrets}/${name}";
    });
    networking.firewall = localLib.mkFirewallRules {
      service = "redis";
      sources = globals.networking.lan.swarmAddresses;
      tcpPorts = lib.attrValues ports;
    };
    services.redis = {
      package = pkgs.redis;
      servers = lib.mapAttrs (name: port: {
        enable = true;
        bind = "127.0.0.1 ${globals.networking.lan.hosts.${config.networking.hostName}.ipv4}";
        inherit port;
        requirePassFile = config.age.secrets."redis_${name}.age".path;
      }) ports;
    };
    systemd.services.redis-backup = lib.mkIf (config.local.redis.databases != [ ]) {
      after = map (name: "redis-${name}.service") config.local.redis.databases;
      description = "Dump Redis databases for backup";
      requires = map (name: "redis-${name}.service") config.local.redis.databases;
      script = ''
        mkdir -p /mnt/data/redis-backups
      ''
      + lib.concatMapStrings (name: ''
        PASSWORD_FILE="${config.age.secrets."redis_${name}.age".path}"
        if [ -f "$PASSWORD_FILE" ]; then
          ${pkgs.valkey}/bin/redis-cli -p ${toString ports.${name}} -a "$(cat "$PASSWORD_FILE")" --no-auth-warning \
            --rdb /mnt/data/redis-backups/${name}.rdb.tmp
          mv /mnt/data/redis-backups/${name}.rdb.tmp /mnt/data/redis-backups/${name}.rdb
        else
          echo "redis_${name}.age not yet available — deploy after rekeying"
        fi
      '') config.local.redis.databases;
      serviceConfig = {
        Type = "oneshot";
      };
      unitConfig.RequiresMountsFor = [ "/mnt/data" ];
    };
    systemd.timers.redis-backup = lib.mkIf (config.local.redis.databases != [ ]) {
      description = "Daily Redis dump timer";
      timerConfig = {
        OnCalendar = "*-*-* 12:00:00";
        Persistent = true;
      };
      wantedBy = [ "timers.target" ];
    };
  };
}
