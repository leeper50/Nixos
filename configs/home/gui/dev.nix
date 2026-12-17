{
  config,
  globals,
  lib,
  pkgs,
  systemType,
  ...
}:
let
  nixdFlake = "(builtins.getFlake \"${config.home.homeDirectory}/Nix\")";
  nixdOptions =
    if systemType == "NixDarwin" then
      { darwin.expr = "${nixdFlake}.darwinConfigurations.${globals.hostName}.options"; }
    else
      { nixos.expr = "${nixdFlake}.nixosConfigurations.${globals.hostName}.options"; };
  vscodeExtensions =
    with pkgs.vscode-extensions;
    [
      arrterian.nix-env-selector
      bradlc.vscode-tailwindcss
      charliermarsh.ruff
      dbaeumer.vscode-eslint
      esbenp.prettier-vscode
      golang.go
      jnoortheen.nix-ide
      mkhl.direnv
      mkhl.shfmt
      ndonfris.fish-lsp
      pkgs.open-vsx.jeanp413.open-remote-ssh
      prisma.prisma
      rust-lang.rust-analyzer
      svelte.svelte-vscode
      tailscale.vscode-tailscale
      tamasfe.even-better-toml
      vadimcn.vscode-lldb
      vscode-icons-team.vscode-icons
    ]
    ++ lib.optionals config.local.packages.ai.claude.enable [ anthropic.claude-code ];
  vscodeUserSettings = {
    "[css]" = {
      "editor.defaultFormatter" = "vscode.css-language-features";
    };
    "[html]" = {
      "editor.defaultFormatter" = "vscode.html-language-features";
    };
    "[javascript]" = {
      "editor.defaultFormatter" = "vscode.typescript-language-features";
    };
    "[json]" = {
      "editor.defaultFormatter" = "vscode.json-language-features";
    };
    "[jsonc]" = {
      "editor.defaultFormatter" = "vscode.json-language-features";
    };
    "[typescript]" = {
      "editor.defaultFormatter" = "vscode.typescript-language-features";
    };
    "[yaml]" = {
      "prettier.tabWidth" = 2;
      "prettier.useTabs" = false;
    };
    "diffEditor.ignoreTrimWhitespace" = false;
    "editor.fontLigatures" = true;
    "editor.formatOnSave" = false;
    "extensions.ignoreRecommendations" = true;
    "files.associations" = {
      "*.css" = "tailwindcss";
    };
    "files.autoSave" = "afterDelay";
    "git.autofetch" = true;
    "git.autoStash" = true;
    "git.confirmSync" = false;
    "git.enableSmartCommit" = true;
    "git.fetchOnPull" = true;
    "js/ts.updateImportsOnFileMove.enabled" = "always";
    "lldb.suppressUpdateNotifications" = true;
    "nix.enableLanguageServer" = true;
    "nix.hiddenLanguageServerErrors" = [
      "textDocument/definition"
      "textDocument/documentSymbol"
    ];
    "nix.serverPath" = "${pkgs.nixd}/bin/nixd";
    "nix.serverSettings".nixd = {
      formatting.command = [ "${pkgs.nixfmt}/bin/nixfmt" ];
      nixpkgs.expr = "import ${nixdFlake}.inputs.nixpkgs-unstable { }";
      options = nixdOptions;
    };
    "prettier.tabWidth" = 4;
    "prettier.useTabs" = true;
    "svelte.enable-ts-plugin" = true;
    "terminal.integrated.initialHint" = false;
    "update.showReleaseNotes" = false;
    "vsicons.dontShowNewVersionMessage" = true;
    "workbench.iconTheme" = "vscode-icons";
    "workbench.secondarySideBar.defaultVisibility" = "hidden";
    "workbench.startupEditor" = "none";
  };
in
{
  options.local.packages.ai = {
    antigravity.enable = lib.mkEnableOption "antigravity ide";
    claude.enable = lib.mkEnableOption "claude";
  };
  config = lib.mkMerge [
    {
      home.packages =
        with pkgs;
        [
          android-tools
          bash-language-server
          cargo
          cargo-update
          delve
          docker-compose-language-service
          fish-lsp
          go
          golangci-lint-langserver
          gopls
          gotools
          jdk25
          just
          just-formatter
          just-lsp
          kotlin
          kotlin-language-server
          lldb_22
          markdown-oxide
          mcp-nixos
          ninja
          nixos-anywhere
          onefetch
          opentofu
          python3
          ragenix
          restic
          rsync
          ruff
          rust-analyzer
          rustc
          shfmt
          svelte-language-server
          tinymist
          terraform-ls
          tombi
          typescript-language-server
          typos-lsp
          unrar
          uv
          vscode-css-languageserver
          vscode-json-languageserver
          yaml-language-server
        ]
        ++ lib.optionals config.local.packages.ai.antigravity.enable [ pkgs.antigravity-cli ]
        ++ lib.optionals config.local.packages.ai.claude.enable [ pkgs.claude-code ];
      programs = {
        antigravity = {
          enable = config.local.packages.ai.antigravity.enable;
          package =
            if pkgs.stdenv.hostPlatform.isLinux then pkgs.pkgs.antigravity-ide-fhs else pkgs.antigravity-ide;
          profiles.default = {
            extensions = vscodeExtensions;
            mutableUserSettings = true;
            userSettings = vscodeUserSettings;
          };
        };
        bun = {
          enable = true;
          settings = {
            test = {
              coverage = true;
              coverageThreshold = 0.9;
            };
          };
        };
        direnv.enable = true;
        gcc.enable = true;
        gitui.enable = true;
        helix = {
          languages = {
            language-server = {
              typos.command = "typos-lsp";
              golang-ci.command = "golangci-lint-langserver";
              gopls.command = "gopls";
            };
            language = [
              {
                auto-format = true;
                formatter = {
                  command = "goimports";
                };
                language-servers = [
                  "golang-ci"
                  "gopls"
                ];
                name = "go";
              }
              {
                file-types = [
                  "env"
                  "ini"
                ];
                name = "ini";
              }
              {
                auto-format = true;
                formatter.command = "nixfmt";
                name = "nix";
              }
              {
                auto-format = true;
                formatter = {
                  arguments = [ "check" ];
                  command = "ruff";
                };
                name = "python";
              }
              {
                language-servers = [
                  "tinymist"
                  "typos"
                ];
                name = "typst";
              }
              {
                auto-format = true;
                file-types = [
                  ".zsh"
                  ".zshrc"
                ];
                formatter = {
                  arguments = [
                    "-s"
                    "-w"
                  ];
                  command = "shfmt";
                };
                language-servers = [
                  "bash-language-server"
                ];
                name = "zsh";
                scope = "zsh";
              }
            ];
          };
        };
        vscodium = {
          enable = true;
          package = if pkgs.stdenv.hostPlatform.isLinux then pkgs.vscodium-fhs else pkgs.vscodium;
          profiles = {
            default = {
              extensions = vscodeExtensions ++ [ pkgs.vscode-extensions.continue.continue ];
              mutableUserSettings = true;
              userSettings = vscodeUserSettings;
            };
          };
        };
      };
    }
  ];
}
