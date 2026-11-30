# Inbound email for example.com is handled by Cloudflare Email Routing.
#
# Apply destination addresses first, verify the confirmation emails received at
# their external inboxes, then run a full apply to enable routing and replace the
# existing Google Workspace MX records.

locals {
  email_routing_destinations = {
    alice = "alice@example.net"
    bob   = "bob@example.net"
  }
}

resource "cloudflare_email_routing_address" "destinations" {
  for_each = local.email_routing_destinations

  account_id = var.CLOUDFLARE_ACCOUNT_ID
  email      = each.value
}

# Onboards the zone and manages the MX, SPF, and DKIM records required for
# inbound Email Routing. This replaces the Google Workspace root MX records.
resource "cloudflare_email_routing_dns" "main" {
  zone_id = cloudflare_zone.main.id
  name    = cloudflare_zone.main.name
}

resource "cloudflare_email_routing_rule" "alice" {
  zone_id = cloudflare_zone.main.id
  name    = "Forward alice@example.com to Alice"
  enabled = true

  matchers = [{
    type  = "literal"
    field = "to"
    value = "alice@${cloudflare_zone.main.name}"
  }]

  actions = [{
    type  = "forward"
    value = [cloudflare_email_routing_address.destinations["alice"].email]
  }]

  depends_on = [cloudflare_email_routing_dns.main]
}

resource "cloudflare_email_routing_rule" "bob" {
  zone_id = cloudflare_zone.main.id
  name    = "Forward bob@example.com to Bob"
  enabled = true

  matchers = [{
    type  = "literal"
    field = "to"
    value = "bob@${cloudflare_zone.main.name}"
  }]

  actions = [{
    type  = "forward"
    value = [cloudflare_email_routing_address.destinations["bob"].email]
  }]

  depends_on = [cloudflare_email_routing_dns.main]
}

resource "cloudflare_email_routing_catch_all" "main" {
  zone_id = cloudflare_zone.main.id
  name    = "Forward all other example.com email to Alice"
  enabled = true

  matchers = [{
    type = "all"
  }]

  actions = [{
    type  = "forward"
    value = [cloudflare_email_routing_address.destinations["alice"].email]
  }]

  depends_on = [cloudflare_email_routing_dns.main]
}
