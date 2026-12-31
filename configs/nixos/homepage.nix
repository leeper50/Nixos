{
  config,
  globals,
  lib,
  localLib,
  self,
  ...
}:
let
  layoutMap = [
    {
      tab = "Apps";
      categories = [
        "Files & Sharing"
        "Personal"
      ];
    }
    {
      tab = "Development";
      categories = [
        "Development"
        "Smart Home"
      ];
    }
    {
      tab = "Media";
      categories = [
        "Arr Stack"
        "Media Consumption"
      ];
    }
    {
      tab = "Admin";
      categories = [
        "Access & Security"
        "Infrastructure"
        "Monitoring & Metrics"
      ];
    }
  ];
  homepageLayout = lib.concatMap (
    { tab, categories }:
    map (category: {
      ${category} = {
        inherit tab;
      };
    }) categories
  ) layoutMap;

  allHostConfigs =
    lib.mapAttrs (_: system: system.config) (
      removeAttrs self.nixosConfigurations (lib.attrNames self.hostAliases)
    )
    // {
      ${config.networking.hostName} = config;
    };

  mkService =
    {
      name,
      svc,
      domain,
    }:
    let
      url =
        if svc.href != "" then
          svc.href
        else if svc.subDomain != "" then
          "https://${svc.subDomain}.${domain}"
        else
          "";
    in
    {
      ${name} =
        lib.optionalAttrs (url != "") {
          href = url;
          siteMonitor = url;
        }
        // lib.optionalAttrs (svc.icon != "") {
          inherit (svc) icon;
        };
    };

  serviceList = lib.concatLists (
    lib.mapAttrsToList (
      _: hostConfig:
      lib.mapAttrsToList (name: svc: {
        inherit name svc;
        domain = hostConfig.local.caddy.domain;
      }) (hostConfig.local.homepage.services or { })
    ) allHostConfigs
  );

  groupedServices = lib.groupBy (entry: entry.svc.category) serviceList;

  homepageServices = lib.mapAttrsToList (category: entries: {
    ${category} = map mkService entries;
  }) groupedServices;
in
{
  options.local.homepage = {
    enable = lib.mkEnableOption "homepage";
    ports.http = lib.mkOption { default = 3004; };
    services = lib.mkOption {
      default = { };
      type = lib.types.attrsOf (
        lib.types.submodule {
          options = {
            category = lib.mkOption {
              description = "Group to put service under. e.g. (DNS)";
              default = "Personal";
              type = lib.types.enum (lib.concatMap (t: t.categories) layoutMap);
            };
            href = lib.mkOption {
              description = "Full URL for external services (overrides subDomain).";
              default = "";
              type = lib.types.str;
            };
            subDomain = lib.mkOption {
              description = "Subdomain portion of url. e.g. (dns)";
              default = "";
              type = lib.types.str;
            };
            icon = lib.mkOption {
              description = "Icon to use for service. e.g. (sh-adguardhome.svg)";
              default = "";
              type = lib.types.str;
            };
          };
        }
      );
    };
  };
  config = lib.mkMerge [
    (lib.mkIf config.local.homepage.enable {

      ## Hardcoded services
      local.homepage.services = {
        "ATT Router" = {
          category = "Infrastructure";
          href = "http://192.168.1.254/";
          icon = "router.webp";
        };
        "TP-Link Router" = {
          category = "Infrastructure";
          href = "http://10.0.0.1/";
          icon = "router.webp";
        };
      };

      services.homepage-dashboard = {
        allowedHosts =
          lib.concatMapStringsSep "," (d: "home.${d}") [
            "dellhplaptop.xyz"
            globals.domains.deviceNetbird
            globals.domains.devicePrimary
          ]
          + lib.concatMapStrings (d: ",home.${d}") (
            globals.domains.aliasesNetbird ++ globals.domains.aliasesPrimary
          );

        enable = true;

        customCSS = ''
          .service-block {
            > * {
              font-weight: normal;
              text-transform: capitalize;
            }
            flex-flow: row-reverse;
            justify-content: space-between;
          }
        '';

        # Find docker containers with homepage labels.
        docker =
          if config.local.docker.enable then
            {
              standalone = {
                socket = "/var/run/docker.sock";
                swarm = false;
              };
              swarm = {
                socket = "/var/run/docker.sock";
                swarm = true;
              };
            }
          else
            { };

        listenPort = config.local.homepage.ports.http;

        ## Build services from entries in config.local.homepage.services;
        services = homepageServices;

        ## Set default settings
        settings = {
          theme = "dark";
          color = "neutral";
          disableCollapse = true;
          headerStyle = "clean";
          showStats = false;
          target = "_self";
          layout = homepageLayout;
        };

        widgets = [
          {
            resources = {
              cpu = true;
              disk = [
                "/"
                "/mnt/attic"
                "/mnt/data"
                "/var/lib/docker"
              ];
              memory = true;
            };
          }
          {
            search = {
              provider = "custom";
              target = "_self";
              url = "https://www.dellhplaptop.xyz/search?q=";
            };
          }
        ];
      };
    })
    (lib.mkIf (config.local.homepage.enable && config.local.docker.enable) {
      systemd.services.homepage-dashboard = {
        after = [ "docker.service" ];
        wants = [ "docker.service" ];
        serviceConfig.SupplementaryGroups = [ "docker" ];
      };
    })
    (lib.mkIf (config.local.homepage.enable && config.local.caddy.enable) {
      services.caddy.virtualHosts = localLib.mkCaddyVirtualHosts {
        home = "reverse_proxy 127.0.0.1:${toString config.local.homepage.ports.http}";
      };
    })
  ];
}
