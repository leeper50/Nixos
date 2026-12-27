/*
  Ollama server, for GUI machines and servers alike.

  - Vulkan by default (hosts override the package, e.g. ollama-rocm)
  - Optional container mode: runs the official image instead of the nixpkgs
    package, on host networking so the NixOS firewall still applies
  - LAN firewall rule, unless bound to loopback
  - Optional sleep inhibitor while a model is loaded
  - Caddy reverse proxy at ai.<domain>

  Enable with: local.packages.ai.ollama.enable = true;
*/
{
  config,
  globals,
  lib,
  localLib,
  pkgs,
  ...
}:
let
  cfg = config.local.packages.ai.ollama;
  port = toString config.services.ollama.port;
  # renovate: datasource=docker
  image = "ollama/ollama:0.40.26@sha256:668c3d617fb5909328accbb74eb435e2fde5573a6b8227636c6d90fa0abf52b5";
  unit =
    if cfg.container.enable then
      "${config.virtualisation.oci-containers.backend}-ollama.service"
    else
      "ollama.service";
  isLoopback = lib.elem cfg.host [
    "127.0.0.1"
    "::1"
    "[::1]"
    "localhost"
  ];
  ollamaInhibit = pkgs.writeShellApplication {
    name = "ollama-inhibit";
    runtimeInputs = [
      pkgs.curl
      pkgs.jq
      pkgs.systemd
    ];
    text = ''
      interval=15
      url=http://127.0.0.1:${port}/api/ps

      loaded() {
        curl -sf --max-time 2 "$url" | jq -e '.models | length > 0' >/dev/null
      }

      if [ "''${1:-}" = hold ]; then
        while loaded; do
          sleep "$interval"
        done
        exit 0
      fi

      while true; do
        if loaded; then
          systemd-inhibit --what=idle:sleep --who=Ollama --why='Model loaded' "$0" hold
        else
          sleep "$interval"
        fi
      done
    '';
  };
in
{
  options.local.packages.ai.ollama = {
    container = {
      enable = lib.mkEnableOption "running Ollama in a container instead of the nixpkgs package";
      gpu = lib.mkOption {
        default = "none";
        description = "GPU to pass into the container.";
        type = lib.types.enum [
          "none"
          "nvidia"
        ];
      };
    };
    context_length = lib.mkOption {
      type = lib.types.int;
      default = 4096;
    };
    enable = lib.mkEnableOption "ollama";
    host = lib.mkOption {
      default = "[::]";
      description = "Listen address. Loopback skips the LAN firewall rule.";
      type = lib.types.str;
    };
    inhibitSleep = lib.mkOption {
      default = true;
      description = "Block idle sleep while a model is loaded.";
      type = lib.types.bool;
    };
  };

  config = lib.mkMerge [
    (lib.mkIf cfg.enable {
      networking.firewall = lib.mkIf (!isLoopback) (
        localLib.mkFirewallRules {
          service = "ollama";
          sources = globals.networking.lan.subnets;
          tcpPorts = [ config.services.ollama.port ];
        }
      );
      # Set even in container mode, so host overrides reach the container too.
      services.ollama = {
        environmentVariables = {
          "OLLAMA_CONTEXT_LENGTH" = toString cfg.context_length;
          "OLLAMA_FLASH_ATTENTION" = "1";
          "OLLAMA_KV_CACHE_TYPE" = "q8_0";
          "OLLAMA_ORIGINS" = "*";
        };
        inherit (cfg) host;
      };
    })
    (lib.mkIf (cfg.enable && !cfg.container.enable) {
      services.ollama = {
        enable = true;
        package = lib.mkDefault pkgs.ollama-vulkan;
      };
    })
    (lib.mkIf (cfg.enable && cfg.container.enable) {
      assertions = [
        {
          assertion = config.services.ollama.loadModels == [ ];
          message = "services.ollama.loadModels is not supported with local.packages.ai.ollama.container.";
        }
      ];
      hardware.nvidia-container-toolkit.enable = lib.mkIf (cfg.container.gpu == "nvidia") true;
      systemd.services.${lib.removeSuffix ".service" unit} = lib.mkIf (cfg.container.gpu == "nvidia") {
        after = [ "nvidia-container-toolkit-cdi-generator.service" ];
        wants = [ "nvidia-container-toolkit-cdi-generator.service" ];
      };
      virtualisation.oci-containers = {
        backend = "docker";
        containers.ollama = {
          environment = config.services.ollama.environmentVariables // {
            OLLAMA_HOST = "${cfg.host}:${port}";
          };
          extraOptions = [
            "--network=host"
          ]
          ++ lib.optional (cfg.container.gpu == "nvidia") "--device=nvidia.com/gpu=all";
          inherit image;
          # Same store as the native service, so models carry over.
          volumes = [ "/var/lib/ollama:/root/.ollama" ];
        };
      };
    })
    (lib.mkIf (cfg.enable && cfg.inhibitSleep) {
      systemd.services.ollama-inhibit = {
        after = [ unit ];
        description = "Block sleep while an Ollama model is loaded";
        partOf = [ unit ];
        wantedBy = [ "multi-user.target" ];
        wants = [ unit ];
        serviceConfig = {
          ExecStart = lib.getExe ollamaInhibit;
          Restart = "always";
          RestartSec = 5;
        };
      };
    })
    (lib.mkIf (cfg.enable && config.services.caddy.enable) {
      services.caddy.virtualHosts = localLib.mkCaddyVirtualHosts {
        ai = "reverse_proxy 127.0.0.1:${port}";
      };
    })
  ];
}
