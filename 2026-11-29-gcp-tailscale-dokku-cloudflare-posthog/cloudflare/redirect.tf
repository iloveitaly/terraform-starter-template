# manage the zone's single redirect for the product site
#
# - use 302 for the product site redirect so browsers avoid caching a permanent redirect
# - the apex and www use DNS-only Webflow records, while single redirects require proxied hostnames
#   https://developers.cloudflare.com/rules/url-forwarding/
# - changes require Zone > Single Redirect > Edit (Dynamic URL Redirects Write) for example.com

resource "cloudflare_ruleset" "acme_public_redirects" {
  zone_id     = data.cloudflare_zone.acme.id
  name        = "redirect example.com"
  description = "temporary redirect of the apex and www to example.org"
  kind        = "zone"
  phase       = "http_request_dynamic_redirect"

  rules = [{
    action      = "redirect"
    description = "send example.com and www to example.org"
    enabled     = true
    expression  = "(http.host eq \"${var.company_domain}\" or http.host eq \"www.${var.company_domain}\")"
    action_parameters = {
      from_value = {
        status_code           = 302
        preserve_query_string = false
        target_url = {
          value = "https://${local.product_site_domain}/"
        }
      }
    }
  }]
}
