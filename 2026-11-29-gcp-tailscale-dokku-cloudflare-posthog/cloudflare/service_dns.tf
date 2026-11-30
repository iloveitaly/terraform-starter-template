# public domains for the standalone geoip / zip-code lookup services, routed through the VM tunnel

resource "cloudflare_dns_record" "acme_app_geoip" {
  zone_id = data.cloudflare_zone.acme.id
  name    = local.subdomains.geoip
  type    = "CNAME"
  content = local.acme_app_tunnel_dns_target
  ttl     = local.dns_ttl_auto
  proxied = true
}

resource "cloudflare_dns_record" "acme_app_zips" {
  zone_id = data.cloudflare_zone.acme.id
  name    = local.subdomains.zips
  type    = "CNAME"
  content = local.acme_app_tunnel_dns_target
  ttl     = local.dns_ttl_auto
  proxied = true
}
