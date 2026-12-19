{
  config,
  globals,
  lib,
  secrets,
  ...
}:
{
  options.local.acme = {
    enable = lib.mkEnableOption "acme";
    certs = lib.mkOption {
      default = { };
      type = lib.types.attrsOf (
        lib.types.submodule {
          options = {
            group = lib.mkOption {
              default = if config.services.caddy.enable then "caddy" else "acme";
              type = lib.types.str;
            };
            provider = lib.mkOption {
              default = "cloudflare";
              type = lib.types.enum [
                "cloudflare"
                "porkbun"
              ];
            };
            wildcard = lib.mkOption {
              default = true;
              type = lib.types.bool;
            };
          };
        }
      );
    };
  };
  config = lib.mkMerge [
    (lib.mkIf config.local.acme.enable {
      age.secrets =
        lib.genAttrs
          (map (provider: "acme_${provider}.age") (
            lib.unique (lib.mapAttrsToList (_: options: options.provider) config.local.acme.certs)
          ))
          (name: {
            file = "${secrets}/${name}";
          });
      # Add machine-specific cert to attrSet as default.
      local.acme.certs."${globals.domains.devicePrimary}" = { };
      security.acme = {
        acceptTerms = true;
        defaults = {
          email = globals.primaryEmail;
          keyType = "RSA3072";
        };
        certs = lib.mapAttrs (name: options: {
          dnsAuthoritativePropagationCheck = true;
          dnsProvider = options.provider;
          dnsRecursivePropagationCheck = true;
          dnsResolver = "1.1.1.1:53";
          environmentFile = config.age.secrets."acme_${options.provider}.age".path;
          extraDomainNames = lib.optional options.wildcard "*.${name}";
          group = options.group;
        }) config.local.acme.certs;
      };
      systemd.services = lib.mapAttrs' (
        name: _:
        lib.nameValuePair "acme-order-renew-${name}" {
          environment.LEGO_DISABLE_CNAME_SUPPORT = "true";
        }
      ) config.local.acme.certs;
    })
    (lib.mkIf (config.local.acme.enable && config.services.netbird.enable) {
      # Add netbird machine cert to attrSet.
      local.acme.certs."${globals.domains.deviceNetbird}" = { };
    })
    (lib.mkIf (config.local.acme.enable && config.services.tailscale.enable) {
      # Add tailscale machine cert to attrSet.
      local.acme.certs."${globals.domains.deviceTailnet}" = { };
    })
    (lib.mkIf (config.local.acme.enable && config.services.zerotierone.enable) {
      # Add zerotier machine cert to attrSet.
      local.acme.certs."${globals.domains.deviceZerotier}" = { };
    })
  ];
}
