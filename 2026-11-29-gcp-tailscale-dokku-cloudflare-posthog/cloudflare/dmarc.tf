# enable Cloudflare DMARC Management for the account's active DNS zones

locals {
  cloudflare_dmarc_reports_url = "https://api.cloudflare.com/client/v4/zones/%s/email/auth/dmarc-reports"
}

data "cloudflare_zones" "dmarc" {
  account = { id = var.CLOUDFLARE_ACCOUNT_ID }
  status  = "active"
  type    = ["full"]
}

data "terracurl_request" "product_site_dmarc_status" {
  name           = "Read DMARC reporting address for ${local.product_site_domain}"
  url            = format(local.cloudflare_dmarc_reports_url, data.cloudflare_zone.product_site.id)
  method         = "GET"
  response_codes = ["200"]

  lifecycle {
    postcondition {
      condition     = can(regex("^[0-9a-f]{32}$", jsondecode(self.response).result.rua_prefix))
      error_message = "Cloudflare did not return a DMARC reporting address for ${local.product_site_domain}."
    }
  }
}

resource "terracurl_request" "acme_dmarc_monitoring" {
  for_each = {
    for zone in data.cloudflare_zones.dmarc.result : zone.name => zone.id
  }

  name = "Enable DMARC monitoring for ${each.key}"
  # enabling monitoring can create or update dmarc dns to include cloudflare's aggregate reporting address
  # email.tf uses the returned rua_prefix to publish the company's aggregate reporting address
  # https://developers.cloudflare.com/api/resources/email_auth/subresources/dmarc_reports/methods/edit/
  url            = format(local.cloudflare_dmarc_reports_url, each.value)
  method         = "PATCH"
  headers        = { "Content-Type" = "application/json" }
  request_body   = jsonencode({ enabled = true })
  response_codes = ["200"]
  skip_destroy   = true

  # the product site's reporting address must already be in its dmarc txt record when enabling monitoring
  depends_on = [cloudflare_dns_record.product_site_dmarc]

  lifecycle {
    postcondition {
      condition     = try(jsondecode(self.response).result.enabled, false)
      error_message = "Cloudflare did not confirm DMARC monitoring for ${each.key}."
    }
  }
}
