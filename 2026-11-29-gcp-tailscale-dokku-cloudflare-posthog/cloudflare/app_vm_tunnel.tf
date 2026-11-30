# publish the Acme Corp application through a provider-independent VM tunnel

# remote ingress configuration reaches Dokku without exposing any public web ports
# schema: https://github.com/cloudflare/terraform-provider-cloudflare/blob/v5.29.0/docs/resources/zero_trust_tunnel_cloudflared.md
resource "cloudflare_zero_trust_tunnel_cloudflared" "acme_vm_tunnel" {
  account_id = var.CLOUDFLARE_ACCOUNT_ID
  name       = "${var.base_name}-vm-tunnel"
  config_src = "cloudflare"
}

# cloudflared runs on the VM, so loopback reaches Dokku's Caddy proxy and lookup containers
resource "cloudflare_zero_trust_tunnel_cloudflared_config" "acme_vm_tunnel" {
  account_id = var.CLOUDFLARE_ACCOUNT_ID
  tunnel_id  = cloudflare_zero_trust_tunnel_cloudflared.acme_vm_tunnel.id
  config = {
    ingress = [
      # TODO I'd prefer to skip Caddy completely and just connect directly to the containers by name. Maybe it makes sense to set up Docker hosts here so we can use named containers. I'm not sure...
      #      port 80 is the caddy server, But since we were behind Cloudflare, it doesn't really add any value for us to have another proxy in the middle of connecting to this domain. So it might just be easier to connect directly.
      {
        hostname = var.production_app_hostname
        service  = local.acme_app_tunnel_origin
      },
      {
        hostname = local.hosts.geoip
        service  = "http://127.0.0.1:${var.lookup_service_ports.geoip}"
      },
      {
        hostname = local.hosts.zips
        service  = "http://127.0.0.1:${var.lookup_service_ports.zipcodes}"
      },
      # unmatched hostnames must not reach other apps sharing this Dokku server
      { service = "http_status:404" },
    ]
  }
}

# the provider only exposes this credential through a stateful data source
# https://registry.terraform.io/providers/cloudflare/cloudflare/5.29.0/docs/data-sources/zero_trust_tunnel_cloudflared_token
data "cloudflare_zero_trust_tunnel_cloudflared_token" "acme_vm_tunnel" {
  account_id = var.CLOUDFLARE_ACCOUNT_ID
  tunnel_id  = cloudflare_zero_trust_tunnel_cloudflared.acme_vm_tunnel.id
}

output "acme_vm_tunnel_token" {
  description = "Connector token installed on the Dokku host during apply"
  value       = data.cloudflare_zero_trust_tunnel_cloudflared_token.acme_vm_tunnel.token
  sensitive   = true
}

# retain a copy for recovery in 1password
resource "onepassword_item" "acme_vm_tunnel" {
  vault    = var.OP_VAULT_UID
  title    = "Acme Corp VM Tunnel"
  category = "login"
  tags     = var.onepassword_managed_tags

  section {
    label = "cloudflared"
    field {
      label = "tunnel-token"
      type  = "CONCEALED"
      value = data.cloudflare_zero_trust_tunnel_cloudflared_token.acme_vm_tunnel.token
    }
  }
}
