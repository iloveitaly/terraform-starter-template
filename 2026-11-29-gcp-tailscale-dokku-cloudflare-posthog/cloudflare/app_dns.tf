# route the public application hostname and its Mailgun DNS records
locals {
  # mail DNS is cached for four hours and both Mailgun relays accept delivery at equal priority
  app_mail_dns_ttl     = 14400
  app_mail_mx_priority = 10

  app_dns_records = {
    app = {
      name    = var.production_app_hostname
      type    = "CNAME"
      content = local.acme_app_tunnel_dns_target
      ttl     = local.dns_ttl_auto
      proxied = true
    }
    mailgun_tracking = {
      name    = "email.${var.production_app_hostname}"
      type    = "CNAME"
      content = "mailgun.org"
      settings = {
        flatten_cname = false
      }
    }

    # TODO I'm very skeptical that we ever actually use this domain for sending emails, and we should consider removing it completely.
    mailgun_mx_a = {
      name     = var.production_app_hostname
      type     = "MX"
      content  = "mxa.mailgun.org"
      priority = local.app_mail_mx_priority
    }
    mailgun_mx_b = {
      name     = var.production_app_hostname
      type     = "MX"
      content  = "mxb.mailgun.org"
      priority = local.app_mail_mx_priority
    }
    # Mailgun issues this DKIM public key for the application sending domain
    mailgun_dkim = {
      name    = "mx._domainkey.${var.production_app_hostname}"
      type    = "TXT"
      content = "\"k=rsa; p=REPLACE_WITH_MAILGUN_DKIM_PUBLIC_KEY\""
    }
    spf = {
      name    = var.production_app_hostname
      type    = "TXT"
      content = "\"v=spf1 include:spf.leadconnectorhq.com include:mailgun.org ~all\""
    }
  }
}

resource "cloudflare_dns_record" "myapp_public_dns" {
  for_each = local.app_dns_records

  # install the ingress before publishing the tunnel target
  depends_on = [cloudflare_zero_trust_tunnel_cloudflared_config.acme_vm_tunnel]

  zone_id  = data.cloudflare_zone.product_site.id
  name     = each.value.name
  type     = each.value.type
  content  = each.value.content
  ttl      = try(each.value.ttl, local.app_mail_dns_ttl)
  proxied  = try(each.value.proxied, false)
  priority = try(each.value.priority, null)
  settings = try(each.value.settings, null)
}
