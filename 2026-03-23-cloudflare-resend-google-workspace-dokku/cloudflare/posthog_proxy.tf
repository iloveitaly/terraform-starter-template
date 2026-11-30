# originally from:
# https://posthog.com/docs/advanced/proxy/cloudflare

# by hosting

resource "cloudflare_worker" "posthog_proxy" {
  account_id = var.CLOUDFLARE_ACCOUNT_ID
  name       = "posthog-proxy"
}

resource "cloudflare_worker_version" "posthog_proxy_version" {
  account_id          = var.CLOUDFLARE_ACCOUNT_ID
  worker_id           = cloudflare_worker.posthog_proxy.id
  compatibility_date  = "2025-03-27"
  main_module         = "worker.js"

  modules = [{
    name         = "worker.js"
    content_file = "posthog_proxy_worker.js"
    content_type = "application/javascript+module"
  }]
}

resource "cloudflare_workers_deployment" "posthog_proxy_deployment" {
  account_id  = var.CLOUDFLARE_ACCOUNT_ID
  script_name = cloudflare_worker.posthog_proxy.name
  strategy    = "percentage"

  versions = [{
    version_id = cloudflare_worker_version.posthog_proxy_version.id
    percentage = 100
  }]
}

resource "cloudflare_workers_custom_domain" "posthog_proxy_domain" {
  account_id = var.CLOUDFLARE_ACCOUNT_ID
  zone_id    = cloudflare_zone.main.id
  service    = cloudflare_worker.posthog_proxy.name

  hostname   = "analytics.${var.domain}"
  environment = "production"

  depends_on = [cloudflare_workers_deployment.posthog_proxy_deployment]
}
