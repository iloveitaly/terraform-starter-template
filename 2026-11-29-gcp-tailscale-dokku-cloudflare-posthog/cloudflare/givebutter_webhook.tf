# forward Givebutter donations to PostHog and the Meta Conversions API
#
# - keep the webhook implementation in this repository as a Cloudflare Worker
# - use the PostHog source transformation as the reference for analytics capture
#   https://us.posthog.com/project/123456/functions/00000000-0000-0000-0000-000000000000
# - send the Meta Donate event from the webhook because the embedded form has no pixel support

resource "cloudflare_worker" "myapp_donation_webhook" {
  account_id    = var.CLOUDFLARE_ACCOUNT_ID
  name          = "givebutter-webhook"
  observability = local.worker_observability
}

resource "cloudflare_worker_version" "myapp_donation_webhook" {
  account_id         = var.CLOUDFLARE_ACCOUNT_ID
  worker_id          = cloudflare_worker.myapp_donation_webhook.id
  compatibility_date = local.worker_compatibility_date
  main_module        = "givebutter_webhook_worker.js"

  # the provider tracks content_file in state, so moving the source can publish a new version
  modules = [{
    name         = "givebutter_webhook_worker.js"
    content_file = "${path.module}/givebutter_webhook_worker.js"
    content_type = "application/javascript+module"
  }]

  bindings = [
    {
      name = "POSTHOG_HOST"
      type = "plain_text"
      text = local.origins.posthog
    },
    {
      name = "POSTHOG_SECRET_KEY"
      type = "secret_text"
      text = local.onepassword_secrets.posthog_secret_key
    },
    {
      name = "GIVEBUTTER_WEBHOOK_SIGNING_SECRET"
      type = "secret_text"
      text = local.onepassword_secrets.givebutter_webhook_signing_secret
    },
    {
      name = "META_PIXEL_ID"
      type = "plain_text"
      # public identifier for the product's conversions pixel
      text = "0000000000000000"
    },
    {
      name = "META_PIXEL_KEY"
      type = "secret_text"
      text = local.onepassword_secrets.meta_pixel_key
    },
  ]
}

resource "cloudflare_workers_deployment" "myapp_donation_webhook" {
  account_id  = var.CLOUDFLARE_ACCOUNT_ID
  script_name = cloudflare_worker.myapp_donation_webhook.name
  strategy    = "percentage"

  versions = [{
    version_id = cloudflare_worker_version.myapp_donation_webhook.id
    percentage = 100
  }]
}

resource "cloudflare_workers_custom_domain" "myapp_donation_webhook" {
  account_id = var.CLOUDFLARE_ACCOUNT_ID
  zone_id    = data.cloudflare_zone.acme.id
  service    = cloudflare_worker.myapp_donation_webhook.name

  hostname = local.hosts.givebutter

  depends_on = [cloudflare_workers_deployment.myapp_donation_webhook]
}
