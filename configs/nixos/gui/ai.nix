/*
  Ollama module for the local AI stack.

  This module provides configuration for:
  - Ollama server with Vulkan support
  - Firewall rules to allow LAN access to Ollama
  - Systemd service to inhibit sleep while models are loaded
  - Caddy reverse proxy integration

  Enable with: local.ollama.enable = true;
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
  cfg = config.local.packages.ai;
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
  options.local.packages.ai = {
    ollama = {
      context_length = lib.mkOption {
        type = lib.types.int;
        default = 4096;
      };
      enable = lib.mkEnableOption "ollama";
    };
    unsloth.enable = lib.mkEnableOption "unsloth-desktop";
  };

  config = lib.mkMerge [
    (lib.mkIf cfg.ollama.enable {
      networking.firewall = localLib.mkFirewallRules {
        service = "ollama";
        sources = globals.networking.lan.subnets;
        tcpPorts = [ config.services.ollama.port ];
      };
      services.ollama = {
        enable = true;
        environmentVariables = {
          "OLLAMA_CONTEXT_LENGTH" = toString cfg.ollama.context_length;
          "OLLAMA_FLASH_ATTENTION" = "1";
          "OLLAMA_KV_CACHE_TYPE" = "q8_0";
          "OLLAMA_ORIGINS" = "*";
        };
        host = "[::]";
        package = lib.mkDefault pkgs.ollama-vulkan;
      };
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
    (lib.mkIf (cfg.ollama.enable && config.services.caddy.enable) {
      services.caddy.virtualHosts = localLib.mkCaddyVirtualHosts {
        ai = "reverse_proxy 127.0.0.1:${toString config.services.ollama.port}";
      };
    })
    (lib.mkIf cfg.unsloth.enable {
      environment.systemPackages = [
        pkgs.unsloth-desktop
      ];
    })
  ];
}
