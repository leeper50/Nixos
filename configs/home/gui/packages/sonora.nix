{
  config,
  lib,
  sonora,
  ...
}:
{
  imports = [ sonora.nixosModules.default ];
  options.local.packages.sonora.enable = lib.mkEnableOption "sonora";
  config = lib.mkIf config.local.packages.sonora.enable {
    nix.settings = {
      extra-substituters = [ "https://sonora.cachix.org" ];
      extra-trusted-public-keys = [
        "sonora.cachix.org-1:qbPeDsvZPbwUWHpQS5Oe0bjz5oHAVscHem+MCzwrc9Q="
      ];
    };
    programs.sonora.enable = true;
  };
}
