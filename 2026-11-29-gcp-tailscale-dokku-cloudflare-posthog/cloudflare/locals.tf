# cloudflare service names, public endpoints, and DNS/Worker constants
locals {
  product_site_domain = "example.org"

  # the compatibility date controls the runtime features enabled for these Workers
  # https://developers.cloudflare.com/workers/configuration/compatibility-dates/
  worker_compatibility_date = "2026-08-07"

  # only proxied DNS records can route traffic to this tunnel address
  # https://developers.cloudflare.com/cloudflare-one/networks/connectors/cloudflare-tunnel/routing-to-tunnel/dns/
  acme_app_tunnel_dns_target = "${cloudflare_zero_trust_tunnel_cloudflared.acme_vm_tunnel.id}.cfargotunnel.com"
  # cloudflared reaches Dokku's HTTP listener on the same VM
  acme_app_tunnel_origin = "http://127.0.0.1:80"

  # scope rotation to the dedicated Dokku Postgres folder
  database_backup_prefix = "dokku-postgres"

  # Cloudflare's main-module name must match the uploaded file name
  database_backup_retention_worker_module = "r2_database_backup_retention_worker.js"

  # enable Workers Logs (7-day Paid retention) and real-time Issues on every Worker.
  # traces are supported by provider 5.29.0 but stay off in this shared block;
  # sentry-proxy opts in on its own.
  # https://developers.cloudflare.com/workers/observability/logs/workers-logs/
  # https://developers.cloudflare.com/workers/observability/issues/
  # https://developers.cloudflare.com/workers/observability/traces/
  worker_observability = {
    enabled            = true
    head_sampling_rate = 1
    issues = {
      enabled = true
    }
    logs = {
      enabled            = true
      head_sampling_rate = 1
      invocation_logs    = true
      persist            = true
    }
  }

  # Cloudflare defines TTL 1 as automatic: https://developers.cloudflare.com/dns/manage-dns-records/reference/ttl/
  dns_ttl_auto = 1

  # single source of truth for every subdomain terraform manages.
  #
  # DNS records, worker custom domains, and the 1password entries the application reads from are all
  # derived from this map, so a hostname is never written down in more than one place.
  subdomains = {
    geoip = "geoip"
    zips  = "zips"
    # using random names to avoid ad blocking tech
    posthog    = "cobalt"
    sentry     = "amber"
    givebutter = "cedar"
    # r2_download.tf - JWT-gated read proxy for the private downloads bucket
    downloads = "downloads"

    # hosted on `ops-host` (outside the context of this repo)
    uptime = "uptime"
  }

  hosts = {
    for service, subdomain in local.subdomains :
    service => "${subdomain}.${data.cloudflare_zone.acme.name}"
  }

  origins = {
    geoip     = "https://${local.hosts.geoip}"
    zips      = "https://${local.hosts.zips}"
    posthog   = "https://${local.hosts.posthog}"
    sentry    = "https://${local.hosts.sentry}"
    downloads = "https://${local.hosts.downloads}"
  }
}
