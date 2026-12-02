locals {
  # Defined in globals.nix (`networking.{tailscale,zerotier}.hosts`) and
  # exported with `nix eval --json .#cloudflareDns`. `just tofu` regenerates
  # this file.
  cloudflare_dns = jsondecode(file("${path.module}/dns.json"))

  # For each network and host, generate apex (<host>.<sub>.<zone>) and
  # wildcard (*.<host>.<sub>.<zone>) A and AAAA records (skipping null
  # addresses).
  dns_records = {
    for network, cfg in local.cloudflare_dns.networks : network => {
      for r in flatten([
        for host, ips in cfg.hosts : concat(
          ips.ipv4 != null ? [
            {
              key     = "${host}-a"
              name    = "${host}.${cfg.subdomain}.${local.cloudflare_dns.zone}"
              type    = "A"
              content = ips.ipv4
            },
            {
              key     = "${host}-wildcard-a"
              name    = "*.${host}.${cfg.subdomain}.${local.cloudflare_dns.zone}"
              type    = "A"
              content = ips.ipv4
            },
          ] : [],
          ips.ipv6 != null ? [
            {
              key     = "${host}-aaaa"
              name    = "${host}.${cfg.subdomain}.${local.cloudflare_dns.zone}"
              type    = "AAAA"
              content = ips.ipv6
            },
            {
              key     = "${host}-wildcard-aaaa"
              name    = "*.${host}.${cfg.subdomain}.${local.cloudflare_dns.zone}"
              type    = "AAAA"
              content = ips.ipv6
            },
          ] : [],
        )
      ]) : r.key => r
    }
  }
}

data "cloudflare_zone" "primary" {
  filter = {
    name = local.cloudflare_dns.zone
  }
}

resource "cloudflare_dns_record" "tailscale" {
  for_each = local.dns_records.tailscale

  zone_id = data.cloudflare_zone.primary.id
  name    = each.value.name
  type    = each.value.type
  content = each.value.content
  ttl     = 1
  proxied = false
  comment = "Managed by OpenTofu (Tailscale)"
}

resource "cloudflare_dns_record" "zerotier" {
  for_each = local.dns_records.zerotier

  zone_id = data.cloudflare_zone.primary.id
  name    = each.value.name
  type    = each.value.type
  content = each.value.content
  ttl     = 1
  proxied = false
  comment = "Managed by OpenTofu (ZeroTier)"
}
