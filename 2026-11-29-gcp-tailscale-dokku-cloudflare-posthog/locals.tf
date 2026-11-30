# shared company identifiers, public configuration, and naming constants for this deployment
locals {
  base_name   = "acme"
  environment = "prod"

  # pin the credit-bearing project for both the root Google provider and GCP module
  gcp_project_id = "acme"
  # Google account email granted IAP recovery tunnel access
  admin_email = "devops@example.com"

  # Retool Cloud's default us-west-2 outbound ranges: https://docs.retool.com/data-sources/reference/ip-allowlist-cloud-orgs
  retool_ssh_source_ranges = ["35.90.103.132/30", "44.208.168.68/30"]

  # company suffix from https://login.tailscale.com/admin/dns
  tailscale_dns_suffix = "tail000000.ts.net"

  # preserve deployed identifiers; environment is exposed through tags and VM labels
  # passed to gcp as vm; the root Google provider uses its location
  acme_vm = {
    name = "${local.base_name}-gcp"
    # pin the company MagicDNS address so Dokku can configure SSH during planning
    tailscale_fqdn = "${local.base_name}-app.${local.tailscale_dns_suffix}"
    region         = "us-central1"
    # a temporary reservation confirmed C4A capacity in -b; -a, -c, and -f reported stockouts
    # capacity is transient: https://docs.cloud.google.com/compute/docs/troubleshooting/troubleshooting-resource-availability
    zone = "us-central1-b"
  }

  # passed to cloudflare and tailscale so generated vault items carry the same environment tag
  onepassword_managed_tags = ["terraform-managed", local.environment]

  # selects the Cloudflare zone and supplies the application hostname shared with GCP/Dokku
  company_domain = "example.com"

  # pass the same tag names to company policy and VM enrollment so their access rules agree
  # modules.tf passes all tags to tailscale policy/CI and each host's tags to its GCP enrollment trust
  tailscale_tags = {
    server         = "tag:server"
    application    = "tag:${local.base_name}"
    external_agent = "tag:${local.base_name}-external-agent"
    ci             = "tag:ci"
    terraform      = "tag:terraform"
  }

  # public hostname served by the VM tunnel, Dokku app, and upload CORS policy
  production_app_hostname = "app.example.org"

  # the tunnel connects to the same loopback ports that Compose publishes
  lookup_service_ports = {
    # https://github.com/observabilitystack/geoip-api
    geoip = 8080
    # https://github.com/iloveitaly/zip-code-database
    zipcodes = 8000
  }

  # Uptime Kuma push URL sent after a successful PostgreSQL backup
  postgres_backup_heartbeat_url = "https://uptime.example.com/api/push/REPLACE_WITH_KUMA_PUSH_TOKEN?status=up&msg=OK&ping="

  # company repositories and exact branch refs trusted to enroll Tailscale CI runners
  tailscale_github_deployments = {
    acme_app = {
      repository = "acme-org/myapp"
      ref        = "refs/heads/master"
    }
  }
}
