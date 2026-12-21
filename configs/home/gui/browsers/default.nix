{
  config,
  globals,
  lib,
  pkgs,
  ...
}:
let
  chromiumPackage = pkgs.chromium;
  firefoxPackage = pkgs.firefox-bin;
  floorpPackage = pkgs.floorp-bin;
  librewolfPackage = if pkgs.stdenv.hostPlatform.isDarwin then pkgs.librewolf else pkgs.librewolf-bin;
  commonFirefoxSettings = {
    enable = true;
    languagePacks = [ "en-US" ];
    profiles = {
      default = {
        bookmarks = {
          force = true;
          settings = import ./bookmarks.nix;
        };
        containers = lib.mapAttrs (_: c: { inherit (c) id color icon; }) (import ./containers.nix);
        containersForce = true;
        isDefault = true;
        name = "default";
        search = import ./search.nix;
        settings = {
          "browser.aboutConfig.showWarning" = false;
          "browser.download.viewableInternally.typeWasRegistered.jxl" = true;
          "browser.startup.homepage" = "https://www.dellhplaptop.xyz";
          "browser.urlbar.trimURLs" = false;
          "extensions.autoDisableScopes" = 0;
          "extensions.update.autoUpdateDefault" = false;
          "extensions.update.enable" = false;
          "general.autoScroll" = true;
          "image.jxl.enabled" = true;
          "layout.css.prefers-color-scheme.content-override" = 0;
          "network.proxy.type" = lib.mkDefault 0;
        };
      };
    };
    policies = import ./policies.nix;
  };
  commonStylixSettings = {
    colorTheme.enable = true;
    profileNames = [ "default" ];
  };
  proxySettings = {
    "browser.fixup.domainsuffixwhitelist.i2p" = true;
    "network.proxy.autoconfig_url" = "https://c.nas.${globals.domains.primary}/public/proxy.pac";
    "network.proxy.type" = 2;
    "network.proxy.no_proxies_on" = lib.strings.join "," (
      globals.networking.lan.subnets
      ++ [
        "buncha.men"
        "dellhplaptop.xyz"
        globals.domains.netbird
        globals.domains.primary
        globals.domains.tailnet
      ]
    );
  };
in
{
  options.local.browsers = {
    chromium.enable = lib.mkEnableOption "chromium";
    firefox.enable = lib.mkEnableOption "firefox";
    floorp.enable = lib.mkEnableOption "floorp";
    librewolf.enable = lib.mkEnableOption "librewolf";
  };
  imports = [ ./extensions.nix ];
  config = lib.mkMerge [
    (lib.mkIf config.local.browsers.chromium.enable {
      programs.chromium = {
        commandLineArgs = [
          "--proxy-pac-url=https://c.nas.${globals.domains.primary}/public/proxy.pac"
        ];
        enable = true;
        package = chromiumPackage;
      };
    })
    (lib.mkIf config.local.browsers.firefox.enable {
      stylix.targets.firefox = commonStylixSettings;
      programs.firefox = lib.recursiveUpdate commonFirefoxSettings {
        package = firefoxPackage;
      };
    })
    (lib.mkIf config.local.browsers.floorp.enable {
      stylix.targets.floorp = commonStylixSettings;
      programs.floorp = lib.recursiveUpdate commonFirefoxSettings {
        package = floorpPackage;
      };
    })
    (lib.mkIf config.local.browsers.librewolf.enable {
      stylix.targets.librewolf = commonStylixSettings;
      programs.librewolf = lib.recursiveUpdate commonFirefoxSettings {
        package = librewolfPackage;
        profiles.default.settings = proxySettings;
      };
    })
  ];
}
