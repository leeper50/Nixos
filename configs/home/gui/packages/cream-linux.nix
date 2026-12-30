{
  creamlinux,
  config,
  lib,
  pkgs,
  ...
}:
{
  options.local.packages.cream-linux.enable = lib.mkEnableOption "cream-linux";
  config = lib.mkIf config.local.packages.cream-linux.enable {
    environment.systemPackages = [ (import creamlinux { inherit pkgs; }) ];
  };
}
