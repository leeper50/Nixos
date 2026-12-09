# Future Goals

Migrate docker services from other repo into nixos.

Options for services
Service:
  enable: true
  ports:
    http_port:
    others:
  homePage setup:
    category: (used as placement key for below)
    service: (used as key for below)
    icon: sh-<service.svg>||<service.webp>
    # Build these from subdomain
    href: https://<service>.${config.local.caddy.domain}
    siteMonitor: https://<service>.${config.local.caddy.domain}