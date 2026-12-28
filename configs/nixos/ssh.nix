{
  lib,
  pkgs,
  globals,
  ...
}:
{
  imports = [ ../known-hosts.nix ];
  # libssh (Dolphin's sftp://) breaks on mldsa44 keys.
  # mldsa keys get their own file libssh doesn't check.
  programs.ssh.knownHostsFiles = [
    (pkgs.writeText "known_hosts_mldsa44" (
      lib.concatStrings (
        lib.mapAttrsToList (
          name: keys:
          lib.optionalString (keys ? mldsa44-ed25519) ''
            ${
              lib.concatMapStringsSep "," (host: "[${host}]:${toString globals.sshPort}") [
                "${name}.${globals.domains.primary}"
                "${name}.${globals.domains.netbird}"
                "${name}.local"
              ]
            } ${keys.mldsa44-ed25519}
          ''
        ) (builtins.intersectAttrs globals.networking.lan.hosts globals.keys.ssh)
      )
    ))
  ];
  services.openssh = {
    allowSFTP = true;
    enable = true;
    hostKeys = [
      {
        path = "/etc/ssh/ssh_host_mldsa44_ed25519_key";
        type = "mldsa44-ed25519";
      }
      {
        path = "/etc/ssh/ssh_host_ed25519_key";
        type = "ed25519";
      }
    ];
    ports = [ globals.sshPort ];
    settings = {
      AllowAgentForwarding = false;
      AllowTcpForwarding = "no";
      Ciphers = [
        "chacha20-poly1305@openssh.com"
        "aes256-gcm@openssh.com"
      ];
      ClientAliveCountMax = 2;
      ClientAliveInterval = 300;
      Compression = "no";
      HostKeyAlgorithms = "ssh-mldsa44-ed25519,ssh-ed25519";
      KbdInteractiveAuthentication = false;
      KexAlgorithms = [
        "mlkem768x25519-sha256"
        "sntrup761x25519-sha512"
        "sntrup761x25519-sha512@openssh.com"
      ];
      LoginGraceTime = 20;
      LogLevel = "VERBOSE";
      Macs = [
        "hmac-sha2-512-etm@openssh.com"
        "hmac-sha2-256-etm@openssh.com"
      ];
      MaxAuthTries = 3;
      MaxSessions = 2;
      PasswordAuthentication = false;
      PermitRootLogin = "prohibit-password";
      PermitTunnel = "no";
      PubkeyAcceptedAlgorithms = "ssh-mldsa44-ed25519,ssh-ed25519,sk-ssh-ed25519@openssh.com";
      PubkeyAuthentication = true;
      TCPKeepAlive = false;
      UseDns = false;
      X11Forwarding = false;
    };
  };
}
