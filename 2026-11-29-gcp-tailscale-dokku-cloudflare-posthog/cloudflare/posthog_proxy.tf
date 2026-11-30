# route the analytics hostname to the PostHog managed proxy
#
# PostHog assigns the upstream CNAME target when the proxy is configured
# https://posthog.com/docs/advanced/proxy/managed-reverse-proxy

resource "cloudflare_dns_record" "myapp_analytics_proxy" {
  zone_id = data.cloudflare_zone.acme.id
  name    = local.subdomains.posthog
  type    = "CNAME"
  # TODO store this target in a 1Password entry
  # the CNAME target is account-specific, not a public constant it's issued by PostHog
  # see more at Settings > Project > Managed reverse proxy in the dashboard
  content = "00000000000000000000.cf-prod-us-proxy.proxyhog.com"
  # cache the stable managed proxy target for one hour
  ttl = 3600
  # PostHog needs a DNS-only record to issue its certificate
  proxied = false
}
