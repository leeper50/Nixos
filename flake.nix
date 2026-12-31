{
  description = "NixOS, nix-darwin, and Proxmox VM configurations";

  inputs = {
    agenix = {
      url = "github:yaxitech/ragenix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    bun2nix = {
      url = "github:nix-community/bun2nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    comin = {
      url = "github:nlewo/comin";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    copyparty = {
      url = "github:9001/copyparty";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    country-ip-blocks = {
      url = "github:ipverse/country-ip-blocks";
      flake = false;
    };
    creamlinux = {
      url = "github:Novattz/creamlinux-installer";
      flake = false;
    };
    darwin = {
      url = "github:nix-darwin/nix-darwin/master";
      inputs.nixpkgs.follows = "nixpkgs-unstable";
    };
    disko = {
      url = "github:nix-community/disko";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    git-hooks = {
      url = "github:cachix/git-hooks.nix";
      inputs.nixpkgs.follows = "nixpkgs-unstable";
    };
    home-manager = {
      url = "github:nix-community/home-manager/release-26.11";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    home-manager-unstable = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs-unstable";
    };
    # Open VSX and VS Code Marketplace extensions not packaged in nixpkgs.
    nix-vscode-extensions = {
      url = "github:nix-community/nix-vscode-extensions";
      inputs.nixpkgs.follows = "nixpkgs-unstable";
    };
    nix-flatpak.url = "github:gmodena/nix-flatpak/?ref=latest";
    # Not following nixpkgs: its node/pnpm builds are tested against its own pin.
    nix-openclaw = {
      url = "github:openclaw/nix-openclaw";
      inputs.home-manager.follows = "home-manager-unstable";
    };
    nixpkgs.url = "github:nixos/nixpkgs/nixos-26.11";
    nixpkgs-unstable.url = "github:nixos/nixpkgs/nixos-unstable";
    nur = {
      url = "github:nix-community/NUR";
      inputs.nixpkgs.follows = "nixpkgs-unstable";
    };
    nvforever = {
      url = "github:Forever-Engine/NVForever";
      inputs.nixpkgs.follows = "nixpkgs-unstable";
    };
    plasma-manager = {
      url = "github:nix-community/plasma-manager";
      inputs.nixpkgs.follows = "nixpkgs-unstable";
      inputs.home-manager.follows = "home-manager-unstable";
    };
    # Agenix secrets, keys.nix and secrets.nix live in a private repo. Every
    # host fetches it over SSH with its host key (see configs/nixos/ssh.nix).
    secrets = {
      url = "git+ssh://git@fj.dellhplaptop.xyz:2222/wleeper13/nix-private.git";
      flake = false;
    };
    stylix = {
      url = "github:nix-community/stylix";
      inputs.nixpkgs.follows = "nixpkgs-unstable";
    };
  };

  outputs =
    inputs:
    let
      inherit (inputs.nixpkgs-unstable) lib;

      # Systems that get a dev shell, formatter and checks.
      forAllSystems = lib.genAttrs [
        "aarch64-darwin"
        "x86_64-linux"
      ];

      hosts = import ./hosts;

      mkGlobals =
        hostName:
        import ./globals.nix {
          inherit lib hostName hosts;
          keys =
            let
              keys = import "${inputs.secrets}/keys.nix";
            in
            if keys ? ssh then keys else { ssh = keys; };
        };

      mkSystem =
        name:
        {
          channel ? "stable",
          class ? "nixos",
          modules,
          profile,
          system ? "x86_64-linux",
          ...
        }:
        let
          isDarwin = class == "darwin";
          isGui = profile == "gui";
          isUnstable =
            if channel == "unstable" then
              true
            else if channel == "stable" then
              false
            else
              throw "Unknown channel '${channel}' for host '${name}' (expected 'stable' or 'unstable')";
          pkgsInput = if isUnstable then inputs.nixpkgs-unstable else inputs.nixpkgs;
          hmInput = if isUnstable then inputs.home-manager-unstable else inputs.home-manager;
          builder = if isDarwin then inputs.darwin.lib.darwinSystem else pkgsInput.lib.nixosSystem;
          hostInputs = {
            inherit (inputs)
              agenix
              bun2nix
              comin
              copyparty
              country-ip-blocks
              disko
              nix-openclaw
              secrets
              self
              ;
            home-manager = hmInput;
            nixpkgs = pkgsInput;
          }
          // lib.optionalAttrs isGui {
            inherit (inputs)
              creamlinux
              nix-flatpak
              nix-vscode-extensions
              nur
              nvforever
              plasma-manager
              stylix
              ;
          };
        in
        builder {
          specialArgs = hostInputs // {
            inherit profile;
            inputs = hostInputs;
            globals = mkGlobals name;
            systemType = if isDarwin then "NixDarwin" else "Nixos";
          };
          modules = modules ++ [
            {
              nixpkgs = {
                config.allowUnfree = true;
                hostPlatform = system;
                overlays = [
                  inputs.bun2nix.overlays.default
                ]
                ++ lib.optionals isGui [
                  inputs.nix-vscode-extensions.overlays.default
                  inputs.nur.overlays.default
                ];
              };
            }
          ];
        };

      hostsByClass = targetClass: lib.filterAttrs (_: host: (host.class or "nixos") == targetClass) hosts;

      preCommitCheck = forAllSystems (
        system:
        inputs.git-hooks.lib.${system}.run {
          src = ./.;
          hooks = {
            deadnix.enable = true;
            nixfmt.enable = true;
            typos = {
              enable = true;
              settings.configPath = "_typos.toml";
            };
          };
        }
      );

      # Alias -> host name, for hosts being renamed (see hosts/default.nix).
      hostAliases = lib.concatMapAttrs (name: host: lib.genAttrs (host.aliases or [ ]) (_: name)) hosts;
      withAliases =
        systems:
        systems
        // lib.mapAttrs (_: name: systems.${name}) (
          lib.filterAttrs (_: name: systems ? ${name}) hostAliases
        );

      darwinConfigurations = withAliases (lib.mapAttrs mkSystem (hostsByClass "darwin"));
      nixosConfigurations = withAliases (lib.mapAttrs mkSystem (hostsByClass "nixos"));
    in
    {
      inherit darwinConfigurations hostAliases nixosConfigurations;

      # Consumed by OpenTofu as OpenTofu/vms.json; regenerated by `just tofu`.
      proxmoxVms = lib.mapAttrs (_: host: host.proxmox) (lib.filterAttrs (_: host: host ? proxmox) hosts);

      # Run by the pre-commit hook and by CI.
      checks = forAllSystems (system: {
        pre-commit = preCommitCheck.${system};
      });

      devShells = forAllSystems (
        system:
        let
          pkgs = inputs.nixpkgs-unstable.legacyPackages.${system};
        in
        {
          default = pkgs.mkShell {
            # Installs the git pre-commit hook on entering the shell.
            inherit (preCommitCheck.${system}) shellHook;
            packages =
              preCommitCheck.${system}.enabledPackages
              ++ [
                pkgs.age
                pkgs.attic-client
                pkgs.fish
                pkgs.jq
                pkgs.just
                pkgs.nh
                pkgs.openssh
                pkgs.opentofu
                pkgs.ragenix
              ]
              # Manual deploys: nixos-rebuild switch --target-host <host>
              ++ lib.optional pkgs.stdenv.hostPlatform.isLinux pkgs.nixos-rebuild-ng;
          };
        }
      );

      formatter = forAllSystems (system: inputs.nixpkgs-unstable.legacyPackages.${system}.nixfmt-tree);
    };
}
