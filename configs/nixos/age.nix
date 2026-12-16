{ globals, ... }:
{
  # Secrets are encrypted to post-quantum age recipients (keys.age.<host>);
  # age won't mix those with SSH recipients in one file.
  age.identityPaths = [
    globals.age.hostIdentity
    "/etc/ssh/ssh_host_ed25519_key"
  ];
}
