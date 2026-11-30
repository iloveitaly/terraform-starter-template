# publish the uptime dashboard through its locally configured Cloudflare tunnel
#
# - the cloudflared host configures ingress in its local YAML
# - Terraform publishes the hostname via CNAME and writes the connector token to 1Password

# Shared 32-byte base64 secret required by Cloudflare for locally-managed tunnels
resource "random_bytes" "acme_uptime_tunnel_secret" {
  length = 32
}

# Uptime dashboard: public HTTPS without an inbound port on the dokku host.
resource "cloudflare_zero_trust_tunnel_cloudflared" "acme_uptime" {
  account_id    = var.CLOUDFLARE_ACCOUNT_ID
  name          = "acme_uptime"
  config_src    = "local"
  tunnel_secret = random_bytes.acme_uptime_tunnel_secret.base64
}

# CNAME targets the tunnel's cfargotunnel.com address, which only resolves when proxied
resource "cloudflare_dns_record" "acme_uptime" {
  zone_id = data.cloudflare_zone.acme.id
  name    = local.subdomains.uptime
  type    = "CNAME"
  content = "${cloudflare_zero_trust_tunnel_cloudflared.acme_uptime.id}.cfargotunnel.com"
  ttl     = local.dns_ttl_auto
  proxied = true
}

# the provider only exposes the connector token through a stateful data source
# https://registry.terraform.io/providers/cloudflare/cloudflare/5.29.0/docs/data-sources/zero_trust_tunnel_cloudflared_token
data "cloudflare_zero_trust_tunnel_cloudflared_token" "acme_uptime" {
  account_id = var.CLOUDFLARE_ACCOUNT_ID
  tunnel_id  = cloudflare_zero_trust_tunnel_cloudflared.acme_uptime.id
}

resource "onepassword_item" "acme_uptime_tunnel" {
  vault    = var.OP_VAULT_UID
  title    = "Acme Corp Uptime Cloudflare Tunnel"
  category = "login"
  tags     = var.onepassword_managed_tags

  section {
    label = "cloudflared"

    field {
      label = "tunnel-token"
      type  = "CONCEALED"
      value = data.cloudflare_zero_trust_tunnel_cloudflared_token.acme_uptime.token
    }

    field {
      label = "tunnel-id"
      type  = "STRING"
      value = cloudflare_zero_trust_tunnel_cloudflared.acme_uptime.id
    }
  }
}
