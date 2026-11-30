# configure the company domain's DreamHost email until we receive GCP credits
#
# the DreamHost server includes mail hosting for this domain

locals {
  # addresses published by DreamHost for domains with externally hosted DNS
  dreamhost_email_a_records = {
    mail            = "192.0.2.20"
    mailboxes       = "192.0.2.21"
    "www.mailboxes" = "192.0.2.21"
    webmail         = "192.0.2.22"
    "www.webmail"   = "192.0.2.22"
  }
}

# mailchannels.net belongs to MailChannels, which filters spam and relays mail for DreamHost
resource "cloudflare_dns_record" "dreamhost_mx" {
  for_each = toset([
    "mx1.mailchannels.net",
    "mx2.mailchannels.net",
  ])

  zone_id = data.cloudflare_zone.acme.id
  name    = "@"
  type    = "MX"
  content = each.value
  # let either MailChannels relay receive mail as the primary MX
  priority = 0
  ttl      = local.dns_ttl_auto
}

# A records DreamHost publishes for this domain and expects to find when DNS is hosted elsewhere.
# `mail` is the shared IMAP/SMTP gateway (imap.dreamhost.com / smtp.dreamhost.com).
# `mailboxes` and `webmail` are the mailbox admin UI and webmail vhosts.
# DNS-only: proxying would send mail clients at Cloudflare instead of DreamHost.

resource "cloudflare_dns_record" "dreamhost_email_a" {
  for_each = local.dreamhost_email_a_records

  zone_id = data.cloudflare_zone.acme.id
  name    = each.key
  type    = "A"
  content = each.value
  ttl     = local.dns_ttl_auto
  proxied = false
}
