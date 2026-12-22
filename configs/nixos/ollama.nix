/*
  Ollama server, for GUI machines and servers alike.

  - Vulkan by default (hosts override the package, e.g. ollama-rocm)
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
      url=http://127.0.0.1:${toString config.services.ollama.port}/api/ps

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
      services.ollama = {
        enable = true;
        environmentVariables = {
          "OLLAMA_CONTEXT_LENGTH" = toString cfg.context_length;
          "OLLAMA_FLASH_ATTENTION" = "1";
          "OLLAMA_KV_CACHE_TYPE" = "q8_0";
          "OLLAMA_ORIGINS" = "*";
        };
        inherit (cfg) host;
        package = lib.mkDefault pkgs.ollama-vulkan;
      };
    })
    (lib.mkIf (cfg.enable && cfg.inhibitSleep) {
      systemd.services.ollama-inhibit = {
        after = [ "ollama.service" ];
        description = "Block sleep while an Ollama model is loaded";
        partOf = [ "ollama.service" ];
        wantedBy = [ "multi-user.target" ];
        wants = [ "ollama.service" ];
        serviceConfig = {
          ExecStart = lib.getExe ollamaInhibit;
          Restart = "always";
          RestartSec = 5;
        };
      };
    })
    (lib.mkIf (cfg.enable && config.services.caddy.enable) {
      services.caddy.virtualHosts = localLib.mkCaddyVirtualHosts {
        ai = "reverse_proxy 127.0.0.1:${toString config.services.ollama.port}";
      };
    })
  ];
}
