# look up the existing company DNS zone managed by Cloudflare
data "cloudflare_zone" "acme" {
  filter = {
    name = var.company_domain
  }
}

data "cloudflare_zone" "product_site" {
  filter = {
    name = local.product_site_domain
  }
}

# all proxied records on this zone terminate at Cloudflare Workers, R2, or Cloudflare Tunnels
# note: requires Zone > Zone Settings > Edit on the Cloudflare API token
resource "cloudflare_zone_setting" "acme_origin_tls" {
  zone_id    = data.cloudflare_zone.acme.id
  setting_id = "ssl"
  value      = "strict"
}
