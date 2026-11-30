# publish the Sentry ingestion proxy and its public domain
#
# a Worker parses each envelope and validates its DSN before forwarding it to Sentry
# https://docs.sentry.io/platforms/javascript/troubleshooting/#dealing-with-ad-blockers

resource "cloudflare_worker" "myapp_error_proxy" {
  account_id = var.CLOUDFLARE_ACCOUNT_ID
  name       = "sentry-proxy"
  # traces are supported by cloudflare provider 5.29.0. keep them on this worker
  # only so other workers stay on the shared logs and issues settings.
  # omit propagation_policy: the provider leaves it unset unless configured, and
  # sending it 403s on accounts without trace-context propagation.
  # https://developers.cloudflare.com/workers/observability/traces/
  # https://github.com/cloudflare/terraform-provider-cloudflare/blob/v5.29.0/internal/services/worker/schema.go
  observability = merge(local.worker_observability, {
    # 1 samples every request. 0.1 keeps traces on 10% of envelopes.
    traces = {
      enabled            = true
      head_sampling_rate = 0.1
      persist            = true
    }
  })
}

resource "cloudflare_worker_version" "myapp_error_proxy" {
  account_id         = var.CLOUDFLARE_ACCOUNT_ID
  worker_id          = cloudflare_worker.myapp_error_proxy.id
  compatibility_date = local.worker_compatibility_date
  main_module        = "worker.js"

  # Cloudflare resolves the entry point by the uploaded name, even when the local filename differs
  modules = [{
    name         = "worker.js"
    content_file = "${path.module}/sentry_proxy_worker.js"
    content_type = "application/javascript+module"
  }]
}

resource "cloudflare_workers_deployment" "myapp_error_proxy" {
  account_id  = var.CLOUDFLARE_ACCOUNT_ID
  script_name = cloudflare_worker.myapp_error_proxy.name
  strategy    = "percentage"

  versions = [{
    version_id = cloudflare_worker_version.myapp_error_proxy.id
    percentage = 100
  }]
}

resource "cloudflare_workers_custom_domain" "myapp_error_proxy" {
  account_id = var.CLOUDFLARE_ACCOUNT_ID
  zone_id    = data.cloudflare_zone.acme.id
  service    = cloudflare_worker.myapp_error_proxy.name

  hostname = local.hosts.sentry

  depends_on = [cloudflare_workers_deployment.myapp_error_proxy]
}
