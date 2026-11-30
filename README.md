# Terraform Starter Templates

A collection of real, battle-tested OpenTofu / Terraform (and supporting infra) configurations extracted from production projects, anonymized, and kept around as working reference code.

## Goals

- **Proven patterns over theory**: Keep real provider version constraints, resource wiring, and comments documenting provider quirks or cutover procedures.
- **Zero project leakage**: All examples are stripped of secrets, state files, account/project IDs, domains, IPs, and names before being committed.
- **Copy-and-adapt friendly**: Pull individual files or full directories into new projects as starting points.

## Examples

### [`2026-11-29-gcp-tailscale-dokku-cloudflare-posthog/`](./2026-11-29-gcp-tailscale-dokku-cloudflare-posthog)

Multi-module OpenTofu stack with encrypted R2 remote state (`state_encryption.tf`, `deployment_state.tf`), ephemeral 1Password provider auth (`onepassword_secrets.tf`), local OpenSSH discovery via `ssh -G` + `jc` (`ssh_identity.tf`), guarded `Justfile` + `mise.toml`, Dokku/Railway deployment recipes (`dokku.justfile`, `railway.justfile`), and full operator runbooks:

- **[`cloudflare/`](./2026-11-29-gcp-tailscale-dokku-cloudflare-posthog/cloudflare)** — Cloudflare v5 zones, strict Origin TLS, DNS & redirects, DMARC Management via `terracurl` (`dmarc.tf`, `email.tf`, `dreamhost_email.tf`, `app_dns.tf`), Zero Trust tunnels (`app_vm_tunnel.tf`, `tunnel.tf`), PostHog managed proxy (`posthog_proxy.tf`), Sentry envelope proxy with 10% Worker traces & 429 logging (`sentry_proxy.tf`, `sentry_proxy_worker.js`), Givebutter → PostHog + Meta CAPI webhook Worker (`givebutter_webhook.tf`), JWT-gated private R2 download Worker (`r2_bucket.tf`, `r2_download.tf`), public upload R2 buckets with CORS & lifecycle (`r2_public_uploads.tf`), database & Hermes backup R2 buckets with 30-day immutability locks and cron retention Workers (`r2_bucket_database_backups.tf`, `r2_bucket_hermes_backups.tf`), and scoped monitoring tokens (`hermes_workers_monitoring.tf`).
- **[`gcp/`](./2026-11-29-gcp-tailscale-dokku-cloudflare-posthog/gcp)** — GCP ARM64 (`c4a-standard-2`) Compute Engine VMs with retained Hyperdisk Balanced boot disks, swap cloud-init, VPCs & static IPv4s, IAP + Retool SSH firewalls, Tailscale workload-identity federation (`tailscale/tailscale/cloudinit`), C4A reservations & 1-year CUD commitments, Dokku installation (`dokku_install.tf`), and separate external-agent VM (`external_agent*.tf`).
- **[`dokku/`](./2026-11-29-gcp-tailscale-dokku-cloudflare-posthog/dokku)** — Dokku app, PostgreSQL & Redis services (`app.tf`), Docker Compose auxiliary stack with GeoIP, ZIP codes, `cloudflared`, Watchtower, and image cleanup (`containers.tf`, `compose.yaml.tftpl`, `cloudflared_token.tf`), daily R2 Postgres backups + Uptime Kuma heartbeat (`postgres_backups.tf`), read-only Postgres role synced to 1Password (`postgres_read_only.tf`), restricted Retool SSH tunnel account (`retool_ssh.tf`), and Vector log shipping to BetterStack + PostHog OTLP (`vector.tf`, `vector.json.tftpl`).
- **[`tailscale/`](./2026-11-29-gcp-tailscale-dokku-cloudflare-posthog/tailscale)** — Tailnet grant-based ACL policy with tests and declarative node sharing (`policy.tf`), MagicDNS, and GitHub Actions OIDC federated identities synced to 1Password (`github.tf`).
- **[`posthog/`](./2026-11-29-gcp-tailscale-dokku-cloudflare-posthog/posthog)** — PostHog HogQL insights (`activity_baseline.tf`, `daily_activity.sql.tftpl`, `transaction_alert.tf`), insight alerts (`alerts.tf`), log-silence alerts (`log_alerts.tf`), and Slack alert delivery functions (`slack_destinations.tf`, `slack-alert-inputs.json`).
- **[`agents/`](./2026-11-29-gcp-tailscale-dokku-cloudflare-posthog/agents)** — SSH-provisioned Hermes agent accounts and Tailscale Serve dashboards (`external_agent_hermes_account.tf`, `install-hermes.sh`) with write-only 1Password login items and scrypt password hashing (`hermes_dashboard_credentials.tf`, `hash_dashboard_password.py`).

### [`2026-03-23-cloudflare-resend-google-workspace-dokku/`](./2026-03-23-cloudflare-resend-google-workspace-dokku)

- **[`cloudflare/`](./2026-03-23-cloudflare-resend-google-workspace-dokku/cloudflare)** — OpenTofu + 1Password + `just` + `mise` setup for managing a Cloudflare v5 zone:
  - Root DNS, bot management, `www` → apex redirect ruleset, and Cloudflare Zero Trust Tunnel with token synced to 1Password (`main.tf`, `providers.tf`)
  - Cloudflare Email Routing setup and Google Workspace cutover runbook (`email_routing.tf`, `google_workspace.tf`, `EMAIL_ROUTING_CUTOVER.md`)
  - Resend outbound email DNS records — MX, SPF, DKIM, DMARC (`resend.tf`)
  - PostHog reverse proxy deployed as a Cloudflare Worker with a custom domain (`posthog_proxy.tf`, `posthog_proxy_worker.js`)
  - `Justfile` + `.envrc` using `op run` / `op read` with an AI/CI safety guard (`_deny_agents`)
- **[`dokku/`](./2026-03-23-cloudflare-resend-google-workspace-dokku/dokku)** — Standalone `Justfile` for building/pushing images via `unregistry` (`docker pussh`), deploying to Dokku, configuring Let's Encrypt, and dumping/restoring Postgres backups.

## Using an Example

1. Copy the relevant directory or `.tf` files into your project.
2. Replace placeholder values (`example.com`, `example.org`, `192.0.2.10`, `alice@example.net`, `MyApp`, `acme`, `C00000000`, `vaultuuid00000000000000000`, etc.) with your own values or secret references.
3. Configure your backend/state storage and credentials (e.g. 1Password `op run` or `.envrc`).
4. Run `tofu init` and `tofu plan` to verify before applying.

## Contributing / Adding Extractions

See [`AGENTS.md`](./AGENTS.md) for the full anonymization checklist and safety rules before committing any new snapshot.
