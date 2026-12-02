# KDE Plasma 6 native Wayland RDP server (KRDP).
{
  config,
  globals,
  lib,
  localLib,
  pkgs,
  ...
}:
let
  cfg = config.local.rdp;
in
{
  options.local.rdp = {
    enable = lib.mkEnableOption "KRDP remote desktop server";
    port = lib.mkOption {
      default = 3389;
      description = "TCP port the RDP server listens on.";
      type = lib.types.port;
    };
  };
  config = lib.mkMerge [
    (lib.mkIf cfg.enable {
      assertions = [
        {
          assertion = config.services.desktopManager.plasma6.enable;
          message = "local.rdp uses KRDP and requires KDE Plasma 6.";
        }
      ];
      environment = {
        etc."xdg/krdpserverrc".text = ''
          [General]
          AutogenerateCertificates=true
          Autostart=true
          ListenPort=${toString cfg.port}
          SystemUserEnabled=true
        '';
        systemPackages = [ pkgs.kdePackages.krdp ];
      };
      networking.firewall = localLib.mkFirewallRules {
        service = "krdp";
        sources = globals.networking.lan.subnets;
        tcpPorts = [ cfg.port ];
      };
      # Declarative user unit so the ExecStart store path stays valid across
      # NixOS generations (Plasma's GUI-created unit pins an old store path).
      systemd.user.services."app-org.kde.krdpserver" = {
        after = [
          "plasma-core.target"
          "plasma-xdg-desktop-portal-kde.service"
        ];
        description = "KRDP Server";
        serviceConfig = {
          ExecStart = "${pkgs.kdePackages.krdp}/bin/krdpserver";
          Restart = "on-abnormal";
          Type = "exec";
        };
        wantedBy = [ "plasma-workspace.target" ];
      };
    })
  ];
}
