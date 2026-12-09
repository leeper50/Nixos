{ config, lib, ... }:
{
  imports = builtins.filter (file: lib.hasSuffix ".nix" (toString file) && file != ./default.nix) (
    lib.filesystem.listFilesRecursive ./.
  );
  assertions = [
    {
      assertion = !(config.local.adguardhome.enable && config.local.blocky.enable);
      message = "Choose to enable either adguardhome or blocky, not both.";
    }
  ];
}
