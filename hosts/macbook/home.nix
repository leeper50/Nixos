{
  agenix,
  globals,
  lib,
  pkgs,
  profile,
  secrets,
  ...
}:
{
  home.packages = with pkgs; [
    freetube
    filezilla
  ];
  imports = [
    (import ../../configs/home { inherit lib pkgs profile; })
    ../../configs/home/syncthing.nix
    "${secrets}/default.nix"
    agenix.homeManagerModules.default
    (
      { config, ... }:
      {
        age.identityPaths = [
          "${config.home.homeDirectory}/${globals.age.userIdentity}"
          "${config.home.homeDirectory}/.ssh/id_ed25519"
        ];
      }
    )
  ];
  local = {
    browsers = {
      chromium.enable = false;
      firefox.enable = true;
      librewolf.enable = true;
    };
    syncthing = {
      enable = true;
      home = "/Users/walter";
    };
  };
}
