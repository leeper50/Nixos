/*
  OpenClaw gateway (https://github.com/openclaw/nix-openclaw).

  Runs the gateway as the `openclaw` system user on loopback, behind Caddy at
  claw.<domain>, with the workstation's Ollama as its model provider. The
  Control UI asks for the gateway token stored in openclaw_env.age
  (OPENCLAW_GATEWAY_TOKEN=...).

  With wakeMac set, a chat request that finds Ollama down sends Wake-on-LAN
  magic packets to the workstation and waits for Ollama to answer.
*/
{
  config,
  globals,
  inputs,
  lib,
  localLib,
  pkgs,
  secrets,
  ...
}:
let
  cfg = config.local.openclaw;
  port = 18789;
  subDomain = "claw";

  # OpenClaw's provider localService: spawned when the health check fails, it
  # must keep running until healthy ("stopped during startup" otherwise), and
  # is stopped again after idleStopMs.
  wakeOllama = pkgs.writeShellApplication {
    name = "openclaw-wake-ollama";
    runtimeInputs = [
      pkgs.curl
      pkgs.wakeonlan
    ];
    text = ''
      until curl -sf --max-time 2 ${lib.escapeShellArg "${cfg.ollamaUrl}/api/tags"} >/dev/null; do
        wakeonlan ${lib.escapeShellArg cfg.wakeMac}
        sleep 10
      done
      exec sleep infinity
    '';
  };

  # `openclaw` CLI that runs as the gateway's user with its config, state and
  # token, so commands like `openclaw devices approve` talk to the service.
  gateway = config.services.openclaw-gateway;
  openclawCli = pkgs.writeShellApplication {
    name = "openclaw";
    runtimeInputs = [ pkgs.coreutils ];
    text = ''
      if [ "$(id -un)" != ${gateway.user} ]; then
        exec /run/wrappers/bin/sudo -u ${gateway.user} "$0" "$@"
      fi
      set -a
      # shellcheck source=/dev/null
      . ${config.age.secrets.openclaw_env.path}
      set +a
      export OPENCLAW_CONFIG_PATH=${gateway.configPath}
      export OPENCLAW_STATE_DIR=${gateway.stateDir}
      cd ${gateway.stateDir}
      exec ${gateway.package}/bin/openclaw "$@"
    '';
  };

  # Every domain mkCaddyVirtualHosts serves claw.* on.
  domains = [
    config.local.caddy.domain
  ]
  ++ config.local.caddy.extraDomains
  ++ lib.optional config.services.netbird.enable globals.domains.deviceNetbird
  ++ lib.optional config.services.tailscale.enable globals.domains.deviceTailnet
  ++ lib.optional config.services.zerotierone.enable globals.domains.deviceZerotier;
  prebuiltPlugins =
    lib.mapAttrs'
      (name: value: lib.nameValuePair (lib.removePrefix "openclaw-runtime-plugin-" name) value)
      (
        lib.filterAttrs (
          name: _: lib.hasPrefix "openclaw-runtime-plugin-" name
        ) inputs.nix-openclaw.packages.${pkgs.stdenv.hostPlatform.system}
      );
  pluginPackages = prebuiltPlugins // {
    # The prebuilt plugin lacks the crypto library's native binding, which it
    # otherwise downloads into its own (read-only) directory on first use.
    # Use nixpkgs' build from source instead.
    matrix = pkgs.runCommand "${prebuiltPlugins.matrix.name}-nixpkgs-crypto" { } ''
      cp -r ${prebuiltPlugins.matrix} $out
      chmod -R u+w $out
      # The loader and binding go together; the plugin's package.json stays,
      # as OpenClaw checks the dependencies it lists.
      cp ${pkgs.matrix-sdk-crypto-nodejs}/lib/node_modules/@matrix-org/matrix-sdk-crypto-nodejs/{index.js,*.node} \
        $out/node_modules/@matrix-org/matrix-sdk-crypto-nodejs/
    '';
  };
  plugins = lib.unique (
    cfg.plugins
    ++ lib.optional (cfg.webSearchProvider != null) cfg.webSearchProvider
    ++ lib.optional (cfg.matrix.userId != null) "matrix"
  );
  envSecret = id: {
    source = "env";
    provider = "default";
    inherit id;
  };
in
{
  options.local.openclaw = {
    enable = lib.mkEnableOption "OpenClaw gateway";
    contextWindow = lib.mkOption {
      default = 32768;
      description = ''
        Context window of the model. OpenClaw sends it to Ollama as num_ctx on
        every request, overriding the server's OLLAMA_CONTEXT_LENGTH, and
        compacts the conversation to fit it.
      '';
      type = lib.types.int;
    };
    model = lib.mkOption {
      default = null;
      description = ''
        Ollama model name (as in `ollama list`) to declare and use as the
        default agent model. Declaring it means OpenClaw needn't ask Ollama
        about it, so it resolves while the workstation sleeps. Null leaves the
        choice to the Control UI.
      '';
      type = lib.types.nullOr lib.types.str;
    };
    ollamaUrl = lib.mkOption {
      default = "http://${globals.networking.lan.hosts.workstation.ipv4}:11434";
      description = "Native Ollama API URL (without /v1, which breaks tool calling).";
      type = lib.types.str;
    };
    plugins = lib.mkOption {
      default = [ ];
      description = ''
        Runtime plugins to load, by id, from nix-openclaw's prebuilt set
        (packages.<system>.openclaw-runtime-plugin-<id>). `openclaw plugins
        install` can't work here: the config is read-only.
      '';
      example = [ "brave" ];
      type = lib.types.listOf lib.types.str;
    };
    repos = lib.mkOption {
      default = { };
      description = ''
        Git repos (name = URL) kept as read-only mirrors in the agent's
        workspace at repos/<name>: reset to the remote's default branch every
        15 minutes, discarding any local changes.
      '';
      example = {
        Nixos = "https://fj.example.com/me/Nixos.git";
      };
      type = lib.types.attrsOf lib.types.str;
    };
    matrix = {
      allowFrom = lib.mkOption {
        default = [ ];
        description = ''
          Matrix user IDs allowed to DM the agent. Empty leaves new senders
          to pairing: approve their code with
          `openclaw pairing approve matrix <CODE>`.
        '';
        type = lib.types.listOf lib.types.str;
      };
      homeserver = lib.mkOption {
        default = "https://matrix.${globals.domains.primary}";
        description = "Homeserver URL of the agent's account.";
        type = lib.types.str;
      };
      userId = lib.mkOption {
        default = null;
        description = ''
          Matrix account the agent talks as; enables the end-to-end encrypted
          Matrix channel. openclaw_env must hold its MATRIX_ACCESS_TOKEN, which
          alone decides the account: this is documentation.
        '';
        example = "@openclaw:example.com";
        type = lib.types.nullOr lib.types.str;
      };
    };
    utilityModel = lib.mkOption {
      default =
        if config.local.packages.ai.ollama.enable then
          lib.head (config.services.ollama.loadModels ++ [ null ])
        else
          null;
      defaultText = lib.literalMD "the first of `services.ollama.loadModels` when this host runs Ollama";
      description = ''
        Model on this host's own Ollama (local.packages.ai.ollama) for
        OpenClaw's utility work: session titles, recaps, labels, progress
        narration. Keeps that off the primary model, which would otherwise
        wake the workstation. Null leaves it to the primary.
      '';
      type = lib.types.nullOr lib.types.str;
    };
    wakeMac = lib.mkOption {
      default = globals.networking.lan.hosts.workstation.mac or null;
      description = "MAC to send Wake-on-LAN packets to when Ollama is down. Null disables waking.";
      type = lib.types.nullOr lib.types.str;
    };
    webSearchProvider = lib.mkOption {
      default = null;
      description = "Provider for the agent's web_search tool; its plugin is loaded too.";
      example = "duckduckgo";
      type = lib.types.nullOr lib.types.str;
    };
  };

  imports = [ inputs.nix-openclaw.nixosModules.openclaw-gateway ];

  config = lib.mkMerge [
    (lib.mkIf cfg.enable {
      age.secrets.openclaw_env = {
        file = "${secrets}/openclaw_env.age";
        owner = config.services.openclaw-gateway.user;
      };
      assertions = [
        {
          assertion = lib.all (id: pluginPackages ? ${id}) plugins;
          message = "local.openclaw.plugins: no prebuilt plugin for ${
            lib.concatStringsSep ", " (lib.filter (id: !(pluginPackages ? ${id})) plugins)
          }.";
        }
      ];
      environment.systemPackages = [ openclawCli ];
      # The unit doesn't change when only the config or the secret does, so
      # switching would leave the gateway on the old ones.
      systemd.services.openclaw-gateway.restartTriggers = [
        config.environment.etc."openclaw/openclaw.json".source
        config.age.secrets.openclaw_env.file
      ];
      systemd.services.openclaw-repos = lib.mkIf (cfg.repos != { }) {
        after = [ "network-online.target" ];
        description = "Sync OpenClaw's read-only repo mirrors";
        path = [ pkgs.git ];
        requires = [ "network-online.target" ];
        script = lib.concatStrings (
          lib.mapAttrsToList (name: url: ''
            dir=${lib.escapeShellArg "${gateway.stateDir}/workspace/repos/${name}"}
            if [ ! -d "$dir/.git" ]; then
              git clone --quiet ${lib.escapeShellArg url} "$dir"
            fi
            git -C "$dir" fetch --quiet --prune origin
            git -C "$dir" reset --quiet --hard origin/HEAD
            git -C "$dir" clean --quiet -fdx
          '') cfg.repos
        );
        serviceConfig = {
          Group = gateway.group;
          Type = "oneshot";
          User = gateway.user;
        };
      };
      systemd.timers.openclaw-repos = lib.mkIf (cfg.repos != { }) {
        timerConfig = {
          OnBootSec = "2min";
          OnUnitActiveSec = "15min";
        };
        wantedBy = [ "timers.target" ];
      };
      local.homepage.services.OpenClaw = {
        category = "Personal";
        inherit subDomain;
        icon = "sh-openclaw.svg";
      };
      services.openclaw-gateway = {
        enable = true;
        inherit port;
        package = inputs.nix-openclaw.packages.${pkgs.stdenv.hostPlatform.system}.openclaw;
        environmentFiles = [ config.age.secrets.openclaw_env.path ];
        # For the agent's shell: reading repos/ and their history.
        servicePath = [
          pkgs.git
          pkgs.ripgrep
        ];
        config = lib.mkMerge [
          (lib.mkIf (plugins != [ ]) {
            plugins = {
              load.paths = map (id: "${pluginPackages.${id}}") plugins;
              entries = lib.genAttrs plugins (_: {
                enabled = true;
              });
            };
          })
          (lib.mkIf (cfg.webSearchProvider != null) {
            tools.web.search.provider = cfg.webSearchProvider;
          })
          (lib.mkIf (cfg.matrix.userId != null) {
            channels.matrix = {
              enabled = true;
              accessToken = envSecret "MATRIX_ACCESS_TOKEN";
              # Accepts every invite, since a DM starts as one; dm.policy
              # still decides who gets answered, and rooms stay ignored
              # (groupPolicy defaults to an empty allowlist).
              autoJoin = "always";
              encryption = true;
              inherit (cfg.matrix) homeserver;
              # Not userId: given it, the plugin skips whoami and never learns
              # the token's device ID, which encryption needs.
            }
            // lib.optionalAttrs (cfg.matrix.allowFrom != [ ]) {
              dm = {
                policy = "allowlist";
                inherit (cfg.matrix) allowFrom;
              };
            };
          })
          {
            gateway = {
              mode = "local";
              bind = "loopback";
              auth = {
                mode = "token";
                token = {
                  source = "env";
                  provider = "default";
                  id = "OPENCLAW_GATEWAY_TOKEN";
                };
              };
              controlUi.allowedOrigins = map (domain: "https://${subDomain}.${domain}") domains;
              trustedProxies = [ "127.0.0.1" ];
            };
            models.providers.ollama = {
              api = "ollama";
              baseUrl = cfg.ollamaUrl;
            };
          }
          (lib.mkIf (cfg.utilityModel != null) {
            agents.defaults.utilityModel = "ollama-host/${cfg.utilityModel}";
            models.providers.ollama-host = {
              api = "ollama";
              # Marks the keyless server, so it isn't treated as missing auth.
              apiKey = "ollama-local";
              baseUrl = "http://127.0.0.1:${toString config.services.ollama.port}";
              models = [
                {
                  id = cfg.utilityModel;
                  name = cfg.utilityModel;
                  # Same num_ctx as Home Assistant's default, so the two
                  # clients don't make Ollama reload the model back and forth.
                  contextTokens = config.local.packages.ai.ollama.context_length;
                  contextWindow = config.local.packages.ai.ollama.context_length;
                  input = [ "text" ];
                }
              ];
            };
          })
          (lib.mkIf (cfg.wakeMac != null) {
            models.providers.ollama = {
              localService = {
                command = lib.getExe wakeOllama;
                healthUrl = "${cfg.ollamaUrl}/api/tags";
                idleStopMs = 60000;
                readyTimeoutMs = 180000;
              };
              # Resume plus a cold model load can outlast the default timeout.
              timeoutSeconds = 600;
            };
          })
          (lib.mkIf (cfg.model != null) {
            agents.defaults.model.primary = "ollama/${cfg.model}";
            models.providers.ollama.models = [
              {
                id = cfg.model;
                name = cfg.model;
                contextTokens = cfg.contextWindow;
                inherit (cfg) contextWindow;
              }
            ];
          })
        ];
      };
    })
    (lib.mkIf (cfg.enable && config.services.caddy.enable) {
      services.caddy.virtualHosts = localLib.mkCaddyVirtualHosts {
        ${subDomain} = "reverse_proxy 127.0.0.1:${toString port}";
      };
    })
  ];
}
