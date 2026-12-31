{
  config,
  globals,
  lib,
  localLib,
  pkgs,
  secrets,
  ...
}:
let
  ports.hub = 8090;
in
{
  options.local.beszel = {
    hub.enable = lib.mkEnableOption "beszel host";
    agent = {
      enable = lib.mkEnableOption "beszel agent";
      hubHost = lib.mkOption {
        default = "lorkhan.${globals.domains.netbird}";
        type = lib.types.str;
      };
      intelGpu = lib.mkEnableOption "Intel GPU stats via nvtop";
    };
  };
  config = lib.mkMerge [
    (lib.mkIf config.local.beszel.agent.enable {
      age.secrets."beszel_token.age" = {
        file = "${secrets}/beszel_token.age";
        group = "beszel-agent";
        mode = "0444";
      };
      services.beszel.agent = {
        enable = true;
        environment = {
          "HUB_URL" = "http://${config.local.beszel.agent.hubHost}:${toString ports.hub}";
          "KEY" = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAINrW1b08xk0bva1Tyo+fmVAroFqflvQMEhikCpt/WphI";
          "TOKEN_FILE" = config.age.secrets."beszel_token.age".path;
        };
      };
      users.groups.beszel-agent.gid = 992;
    })
    (lib.mkIf (config.local.beszel.agent.enable && config.local.beszel.agent.intelGpu) {
      services.beszel.agent = {
        environment.GPU_COLLECTOR = "nvtop";
        extraPath = [ pkgs.nvtopPackages.intel ];
      };
      systemd.services.beszel-agent.serviceConfig = {
        AmbientCapabilities = [
          "CAP_DAC_READ_SEARCH"
          "CAP_SYS_PTRACE"
        ];
        PrivateUsers = lib.mkForce false;
      };
    })
    (lib.mkIf config.local.beszel.hub.enable {
      local.homepage.services.Beszel = {
        category = "Monitoring & Metrics";
        subDomain = "bs";
        icon = "sh-beszel.svg";
      };
      networking.firewall = localLib.mkFirewallRules {
        service = "beszel";
        sources = globals.networking.docker.subnets;
        tcpPorts = [ ports.hub ];
      };
      services.beszel.hub = {
        enable = true;
        host = "0.0.0.0";
        port = ports.hub;
      };
    })
    (lib.mkIf (config.local.beszel.hub.enable && config.services.caddy.enable) {
      services.caddy.virtualHosts = localLib.mkCaddyVirtualHosts {
        bs = "reverse_proxy 127.0.0.1:${toString ports.hub}";
      };
    })
  ];
}
