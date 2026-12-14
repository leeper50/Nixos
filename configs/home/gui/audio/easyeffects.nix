{ lib, ... }:
let
  ## Build easyeffect presets from AutoEQ
  apoTypes = {
    AP = "Allpass";
    HP = "Hi-pass";
    HPQ = "Hi-pass";
    HS = "Hi-shelf";
    HSC = "Hi-shelf";
    LP = "Lo-pass";
    LPQ = "Lo-pass";
    LS = "Lo-shelf";
    LSC = "Lo-shelf";
    NO = "Notch";
    PK = "Bell";
  };

  toFloat = s: 0.0 + builtins.fromJSON (lib.removePrefix "+" s);

  mkApoPreset =
    file:
    let
      lines = map lib.strings.trim (lib.splitString "\n" (builtins.readFile file));

      preampMatches = lib.concatMap (
        line:
        let
          m = builtins.match "Preamp:[[:space:]]+([+-]?[0-9.]+)[[:space:]]+dB.*" line;
        in
        lib.optional (m != null) (toFloat (builtins.head m))
      ) lines;
      preamp = if preampMatches == [ ] then 0.0 else builtins.head preampMatches;

      parseBand =
        line:
        let
          m = builtins.match "Filter[[:space:]]+[0-9]+:[[:space:]]+(ON|OFF)[[:space:]]+([A-Z]+)[[:space:]]+Fc[[:space:]]+([0-9.]+)[[:space:]]+Hz.*" line;
          gainMatch = builtins.match ".*Gain[[:space:]]+([+-]?[0-9.]+)[[:space:]]+dB.*" line;
          qMatch = builtins.match ".*Q[[:space:]]+([0-9.]+).*" line;
        in
        if m == null then
          null
        else
          {
            frequency = toFloat (builtins.elemAt m 2);
            gain = if gainMatch == null then 0.0 else toFloat (builtins.head gainMatch);
            mode = "APO (DR)";
            mute = builtins.elemAt m 0 == "OFF";
            q = if qMatch == null then 0.707 else toFloat (builtins.head qMatch);
            slope = "x1";
            solo = false;
            type = apoTypes.${builtins.elemAt m 1};
            width = 4.0;
          };

      parsedBands = builtins.filter (b: b != null) (map parseBand lines);
      bands = lib.listToAttrs (
        lib.imap0 (i: band: lib.nameValuePair "band${toString i}" band) parsedBands
      );
    in
    {
      output = {
        blocklist = [ ];
        "equalizer#0" = {
          balance = 0.0;
          bypass = false;
          decramp = "Off";
          input-gain = preamp;
          left = bands;
          mode = "IIR";
          num-bands = builtins.length parsedBands;
          output-gain = 0.0;
          pitch-left = 0.0;
          pitch-right = 0.0;
          right = bands;
          split-channels = false;
        };
        plugins_order = [ "equalizer#0" ];
      };
    };

  eqPresets = {
    "Arctis Nova 7" = ./eq/arctis-nova-7.txt;
    "EarFun Air Pro 4" = ./eq/earfun-air-pro-4.txt;
    "HD 6XX" = ./eq/hd-6xx.txt;
    "KZ ZSN Pro" = ./eq/kz-zsn-pro.txt;
    "Meze 99 Neo" = ./eq/meze-99-neo.txt;
    "Sundara" = ./eq/sundara.txt;
  };

  outputPresets = {
    Default = {
      output = {
        blocklist = [ ];
        plugins_order = [ ];
      };
    };
  }
  // lib.mapAttrs (_: mkApoPreset) eqPresets;

  autoload = {
    "alsa_output.usb-Apple__Inc._USB-C_to_3.5mm_Headphone_Jack_Adapter_DWH148508H7JKLTAW-00.analog-stereo" =
      {
        device-description = "KZ ZSN Pro";
        device-profile = "Headphones";
        preset-name = "KZ ZSN Pro";
      };
    "alsa_output.usb-SteelSeries_Arctis_Nova_7-00.analog-stereo" = {
      device-description = "Wireless Headphones";
      device-profile = "Headphones";
      preset-name = "Arctis Nova 7";
    };
    "alsa_output.usb-FIIO_FiiO_K11-01.analog-stereo" = {
      device-description = "Headphones";
      device-profile = "Headphones";
      preset-name = "HD 6XX";
    };
    "bluez_output.70_5A_6F_6B_6D_DB.1" = {
      device-description = "EarFun Air Pro 4";
      device-profile = "Headphones";
      preset-name = "EarFun Air Pro 4";
    };
  };
in
{
  services.easyeffects = {
    enable = true;
    settings = {
      StreamInputs = {
        useDefaultInputDevice = true;
        plugins = "rnnoise#0";
      };
      StreamOutputs.plugins = "equalizer#0";
      Window = {
        autostartOnLogin = true;
        outputAutoloadingFallbackPreset = "Default";
        outputAutoloadingUsesFallback = true;
      };
    };
  };
  xdg.dataFile =
    (lib.mapAttrs' (
      device: settings:
      lib.nameValuePair "easyeffects/autoload/output/${device}:${settings.device-profile}.json" {
        text = builtins.toJSON ({ inherit device; } // settings);
      }
    ) autoload)
    // (lib.mapAttrs' (
      name: preset:
      lib.nameValuePair "easyeffects/output/${name}.json" {
        text = builtins.toJSON preset;
      }
    ) outputPresets);
}
