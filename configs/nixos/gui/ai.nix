# Desktop AI apps. The Ollama server lives in ../ollama.nix.
{
  config,
  lib,
  pkgs,
  ...
}:
{
  options.local.packages.ai.unsloth.enable = lib.mkEnableOption "unsloth-desktop";

  config = lib.mkIf config.local.packages.ai.unsloth.enable {
    environment.systemPackages = [
      pkgs.unsloth-desktop
    ];
  };
}
