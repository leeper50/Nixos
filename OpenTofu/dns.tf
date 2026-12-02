locals {
  # Defined in globals.nix (`networking.zerotier.hosts`) and exported with
  # `nix eval --json .#zerotierDns`. `just tofu` regenerates this file.
  zerotier_dns = jsondecode(file("${path.module}/dns.json"))

  # For each host, generate apex (<host>.<sub.zone>) and wildcard (*.<host>.<sub.zone>)
  # A and AAAA records (skipping null addresses).
  zerotier_dns_records = {
    for r in flatten([
      for host, ips in local.zerotier_dns.hosts : concat(
        ips.ipv4 != null ? [
          {
            key     = "${host}-a"
            name    = "${host}.${local.zerotier_dns.subdomain}.${local.zerotier_dns.zone}"
            type    = "A"
            content = ips.ipv4
          },
          {
            key     = "${host}-wildcard-a"
            name    = "*.${host}.${local.zerotier_dns.subdomain}.${local.zerotier_dns.zone}"
            type    = "A"
            content = ips.ipv4
          },
        ] : [],
        ips.ipv6 != null ? [
          {
            key     = "${host}-aaaa"
            name    = "${host}.${local.zerotier_dns.subdomain}.${local.zerotier_dns.zone}"
            type    = "AAAA"
            content = ips.ipv6
          },
          {
            key     = "${host}-wildcard-aaaa"
            name    = "*.${host}.${local.zerotier_dns.subdomain}.${local.zerotier_dns.zone}"
            type    = "AAAA"
            content = ips.ipv6
          },
        ] : [],
      )
    ]) : r.key => r
  }
}

data "cloudflare_zone" "primary" {
  filter = {
    name = local.zerotier_dns.zone
  }
}

resource "cloudflare_dns_record" "zerotier" {
  for_each = local.zerotier_dns_records

  zone_id = data.cloudflare_zone.primary.id
  name    = each.value.name
  type    = each.value.type
  content = each.value.content
  ttl     = 1
  proxied = false
  comment = "Managed by OpenTofu (ZeroTier)"
}
