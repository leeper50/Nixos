{ lib, globals, ... }:
{
  # ed25519 only: libssh (Dolphin's sftp://) can't parse mldsa44 keys.
  programs.ssh.knownHosts = lib.mapAttrs (name: keys: {
    publicKey = keys.ed25519;
    hostNames = map (host: "[${host}]:${toString globals.sshPort}") [
      "${name}.${globals.domains.primary}"
      "${name}.${globals.domains.netbird}"
      "${name}.local"
    ];
  }) (builtins.intersectAttrs globals.networking.lan.hosts globals.keys.ssh);
}
