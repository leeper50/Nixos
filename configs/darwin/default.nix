{
  agenix,
  globals,
  lib,
  pkgs,
  self,
  secrets,
  ...
}:
{
  imports = [
    ../known-hosts.nix
    "${secrets}/default.nix"
    agenix.darwinModules.default
  ];
  age.identityPaths = [
    globals.age.hostIdentity
    "/etc/ssh/ssh_host_ed25519_key"
  ];
  age.secrets =
    lib.genAttrs
      [
        "restic_b2_env.age"
        "restic_password_file.age"
        "restic_rustfs_env.age"
        "user_walter_clear.age"
      ]
      (name: {
        file = "${secrets}/${name}";
        group = "1000";
        owner = "1000";
      });
  nixpkgs.overlays = [
    (_: prev: {
      inherit (prev.lixPackageSets.stable)
        nix-eval-jobs
        nix-fast-build
        nixpkgs-review
        ;
    })
  ];
  environment.shells = [
    pkgs.fish
  ];
  homebrew = {
    brews = [ ];
    casks = [
      "elegoo-slicer"
      "freac"
      "keepassxc"
      "netbird-app"
      "onlyoffice"
      "parsec"
      "qview"
    ];
    enable = true;
    enableFishIntegration = true;
  };
  home-manager.backupFileExtension = "home_manager_backup";
  nix = {
    gc = {
      automatic = true;
      options = "--delete-older-than 7d";
    };
    package = pkgs.lixPackageSets.stable.lix;
    settings = {
      auto-optimise-store = true;
      experimental-features = "nix-command flakes";
      post-build-hook = toString (
        pkgs.writeShellScript "post-build-hook" ''
          set -euf
          export IFS=' '
          chmod -R u+w $OUT_PATHS 2>/dev/null || true
        ''
      );
    };
  };
  networking.hostName = globals.hostName;
  programs.fish.enable = true;
  system.configurationRevision = self.rev or self.dirtyRev or null;
  system.defaults = {
    dock = {
      autohide = true;
      minimize-to-application = true;
      persistent-apps = [
        {
          app = "/Users/walter/Applications/Home Manager Apps/Firefox.app";
        }
        {
          app = "/Users/walter/Applications/Home Manager Apps/kitty.app";
        }
        {
          app = "/Users/walter/Applications/Home Manager Apps/VSCodium.app";
        }
        {
          app = "/System/Applications/System Settings.app";
        }
      ];
      show-recents = false;
      tilesize = 64;
      wvous-bl-corner = 1;
      wvous-br-corner = 1;
      wvous-tl-corner = 1;
      wvous-tr-corner = 1;
    };
    finder = {
      _FXShowPosixPathInTitle = true;
      _FXSortFoldersFirst = true;
      AppleShowAllExtensions = true;
      FXDefaultSearchScope = "SCcf";
      FXEnableExtensionChangeWarning = false;
      FXPreferredViewStyle = "clmv";
      FXRemoveOldTrashItems = true;
      ShowPathbar = true;
    };
    NSGlobalDomain = {
      "com.apple.swipescrolldirection" = false;
    };
    trackpad = {
      Clicking = true;
    };
  };
  system.primaryUser = "walter";
  system.stateVersion = 6;
  time.timeZone = globals.timeZone;
  users.users.walter = {
    home = "/Users/walter";
    shell = pkgs.fish;
  };
}
