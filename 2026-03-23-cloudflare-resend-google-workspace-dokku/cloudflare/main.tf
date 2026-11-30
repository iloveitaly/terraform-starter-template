
resource "cloudflare_zone" "main" {
  account = {
    id = var.CLOUDFLARE_ACCOUNT_ID
  }

  name = var.domain
  type = "full"
}

resource "cloudflare_bot_management" "root_zone_bot_management" {
  zone_id = cloudflare_zone.main.id

  ai_bots_protection = "disabled"
  crawler_protection = "disabled"

  enable_js             = false
  fight_mode            = false
  is_robots_txt_managed = false
}

resource "cloudflare_dns_record" "main_a" {
  zone_id = cloudflare_zone.main.id
  name    = "@"
  type    = "A"
  # TODO we should pull this from 1p, this is the cloud app server
  content = "192.0.2.10"
  ttl     = 1 # Auto TTL
  proxied = true

  comment = "app server"
}

variable "OP_VAULT_UID" {
  type        = string
  description = "1Password Vault UID"
  sensitive   = true
}

# Cloudflare Tunnel for geo.example.com: config is handled in the host config
resource "cloudflare_zero_trust_tunnel_cloudflared" "geo_tunnel" {
  account_id    = var.CLOUDFLARE_ACCOUNT_ID
  name          = "geo-ip-service"

  # locally managed config doesn't seem well supported at all
  # it seems like we can specify the yml locally, so I'm not sure exactly why we wouldn't have cloudflare manage the config
  # if we locally manage the config, we need to create the token, but it seems like you need a permissions JSON file instead
  # of a token in that case. There's something funky going on here.
  config_src    = "cloudflare"
}

data "cloudflare_zero_trust_tunnel_cloudflared_token" "geo_tunnel" {
  account_id = var.CLOUDFLARE_ACCOUNT_ID
  tunnel_id  = cloudflare_zero_trust_tunnel_cloudflared.geo_tunnel.id
}

locals {
  # for whatever reason, the generated terraform config doesn't include the CNAME for the tunnel
  # so we need to manually set it here.
  cfargotunnel_cname = "${cloudflare_zero_trust_tunnel_cloudflared.geo_tunnel.id}.cfargotunnel.com"
}

resource "onepassword_item" "geo_tunnel_token" {
  vault = var.OP_VAULT_UID

  title    = "MyApp Cloudflare Tunnel Token"
  category = "password"
  tags     = ["terraform"]

  password = data.cloudflare_zero_trust_tunnel_cloudflared_token.geo_tunnel.token

  note_value = "{geoip,zips}.example.com cloudflare tunnel"
}

resource "cloudflare_dns_record" "geo_tunnel_cname" {
  zone_id = cloudflare_zone.main.id
  name    = "geoip"
  type    = "CNAME"
  content = local.cfargotunnel_cname
  ttl     = 1 # Auto TTL
  proxied = true
  comment = "CNAME for geoip service"
}

resource "cloudflare_dns_record" "zips_tunnel_cname" {
  zone_id = cloudflare_zone.main.id
  name    = "zips"
  type    = "CNAME"
  content = local.cfargotunnel_cname
  ttl     = 1 # Auto TTL
  proxied = true
  comment = "CNAME for zips service"
}

resource "cloudflare_dns_record" "www" {
  zone_id = cloudflare_zone.main.id
  name    = "www"
  type    = "CNAME"
  content = var.domain
  ttl     = 1
  proxied = true
}

resource "cloudflare_ruleset" "www_redirect" {
  zone_id = cloudflare_zone.main.id
  name    = "WWW to apex redirect"
  kind    = "zone"
  phase   = "http_request_dynamic_redirect"

  rules = [
    {
      action      = "redirect"
      expression  = "(http.host eq \"www.${var.domain}\")"
      description = "Permanent redirect www to apex"

      action_parameters = {
        from_value = {
          status_code           = 301
          preserve_query_string = true
          target_url = {
            value = "https://${var.domain}"
          }
        }
      }
    }
  ]
}
