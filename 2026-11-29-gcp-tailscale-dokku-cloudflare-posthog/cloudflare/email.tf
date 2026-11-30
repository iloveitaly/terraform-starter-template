# configure spf, dkim, and dmarc for the company and product site apex domains

locals {
  # preserve the four-hour ttl configured on the product site's clerk dkim selectors
  product_site_dkim_ttl = 14400
}

# spf evaluates one record per hostname, so mailgun and dreamhost share the apex policy
resource "cloudflare_dns_record" "acme_mail_spf" {
  zone_id = data.cloudflare_zone.acme.id
  name    = var.company_domain
  type    = "TXT"
  content = "\"v=spf1 include:mailgun.org include:netblocks.dreamhost.com include:relay.mailchannels.net ~all\""
  ttl     = local.dns_ttl_auto
  proxied = false
}

# drop the missing dreamhost record from state while adopting the live apex record by its id
removed {
  from = cloudflare_dns_record.dreamhost_spf

  lifecycle {
    destroy = false
  }
}

# Public key DreamHost signs example.com mail with. Copied from their authoritative
# zone (ns1.dreamhost.com). The two TXT strings there join into this single value.
resource "cloudflare_dns_record" "dreamhost_dkim" {
  zone_id = data.cloudflare_zone.acme.id
  name    = "dreamhost._domainkey"
  type    = "TXT"
  content = "v=DKIM1; k=rsa; h=sha256; p=REPLACE_WITH_DREAMHOST_DKIM_PUBLIC_KEY"
  ttl     = local.dns_ttl_auto
}

# quarantine limits spoofing while giving recipients a chance to recover legitimate mail from spam
# aggregate reports are reviewed in Cloudflare DMARC Management
resource "cloudflare_dns_record" "acme_mail_dmarc" {
  zone_id = data.cloudflare_zone.acme.id
  name    = "_dmarc"
  type    = "TXT"
  ttl     = local.dns_ttl_auto

  # publish the zone-specific reporting address returned by the enablement request in dmarc.tf
  content = format(
    "v=DMARC1; p=quarantine; rua=mailto:%s@dmarc-reports.cloudflare.net; fo=1",
    jsondecode(terracurl_request.acme_dmarc_monitoring[var.company_domain].response).result.rua_prefix,
  )
}

resource "cloudflare_dns_record" "product_site_spf" {
  zone_id = data.cloudflare_zone.product_site.id
  name    = local.product_site_domain
  type    = "TXT"
  content = "\"v=spf1 include:_spf.google.com include:mailgun.org include:spf.leadconnectorhq.com ~all\""
  ttl     = local.dns_ttl_auto
  proxied = false
}

resource "cloudflare_dns_record" "product_site_dkim" {
  for_each = {
    clk = {
      type    = "CNAME"
      content = "dkim1.example00000.clerk.services"
      ttl     = local.product_site_dkim_ttl
    }
    clk2 = {
      type    = "CNAME"
      content = "dkim2.example00000.clerk.services"
      ttl     = local.product_site_dkim_ttl
    }
    google = {
      type    = "TXT"
      content = "\"v=DKIM1; k=rsa; p=REPLACE_WITH_GOOGLE_DKIM_PUBLIC_KEY\""
      ttl     = local.dns_ttl_auto
    }
  }

  zone_id = data.cloudflare_zone.product_site.id
  name    = "${each.key}._domainkey.${local.product_site_domain}"
  type    = each.value.type
  content = each.value.content
  ttl     = each.value.ttl
  proxied = false

  # return the cname so receivers can look up the sender's dkim public key
  settings = each.value.type == "CNAME" ? { flatten_cname = false } : null
}

moved {
  from = cloudflare_dns_record.acme_dmarc_records["_dmarc.example.org"]
  to   = cloudflare_dns_record.product_site_dmarc
}

# preserve the non-apex and other-domain records outside the apex email configuration
removed {
  from = cloudflare_dns_record.acme_dmarc_records

  lifecycle {
    destroy = false
  }
}

# publish the product site's policy in cloudflare dns and preserve the existing reporting destinations
resource "cloudflare_dns_record" "product_site_dmarc" {
  zone_id = data.cloudflare_zone.product_site.id
  name    = "_dmarc.${local.product_site_domain}"
  type    = "TXT"
  ttl     = local.dns_ttl_auto
  proxied = false

  content = format(
    "\"v=DMARC1; p=none; rua=%s; ruf=%s; fo=1\"",
    join(",", [
      "mailto:example000@rua.easydmarc.eu",
      "mailto:example@ar.glockapps.com",
      "mailto:${jsondecode(data.terracurl_request.product_site_dmarc_status.response).result.rua_prefix}@dmarc-reports.cloudflare.net",
    ]),
    "mailto:example000@ruf.easydmarc.eu,mailto:example@fr.glockapps.com",
  )
}
