# Terraform Starter Templates

A collection of real, battle-tested OpenTofu / Terraform (and supporting infra) configurations extracted from production projects, anonymized, and kept around as working reference code.

## Goals

- **Proven patterns over theory**: Keep real provider version constraints, resource wiring, and comments documenting provider quirks or cutover procedures.
- **Zero project leakage**: All examples are stripped of secrets, state files, account/project IDs, domains, IPs, and names before being committed.
- **Copy-and-adapt friendly**: Pull individual files or full directories into new projects as starting points.

## Examples

### [`2026-03-23/`](./2026-03-23)

- **[`cloudflare/`](./2026-03-23/cloudflare)** — OpenTofu + 1Password + `just` + `mise` setup for managing a Cloudflare v5 zone:
  - Root DNS, bot management, `www` → apex redirect ruleset, and Cloudflare Zero Trust Tunnel with token synced to 1Password (`main.tf`, `providers.tf`)
  - Cloudflare Email Routing setup and Google Workspace cutover runbook (`email_routing.tf`, `google_workspace.tf`, `EMAIL_ROUTING_CUTOVER.md`)
  - Resend outbound email DNS records — MX, SPF, DKIM, DMARC (`resend.tf`)
  - PostHog reverse proxy deployed as a Cloudflare Worker with a custom domain (`posthog_proxy.tf`, `posthog_proxy_worker.js`)
  - `Justfile` + `.envrc` using `op run` / `op read` with an AI/CI safety guard (`_deny_agents`)
- **[`dokku/`](./2026-03-23/dokku)** — Standalone `Justfile` for building/pushing images via `unregistry` (`docker pussh`), deploying to Dokku, configuring Let's Encrypt, and dumping/restoring Postgres backups.

## Using an Example

1. Copy the relevant directory or `.tf` files into your project.
2. Replace placeholder values (`example.com`, `192.0.2.10`, `alice@example.net`, `MyApp`, `C00000000`, etc.) with your own values or secret references.
3. Configure your backend/state storage and credentials (e.g. 1Password `op run` or `.envrc`).
4. Run `tofu init` and `tofu plan` to verify before applying.

## Contributing / Adding Extractions

See [`AGENTS.md`](./AGENTS.md) for the full anonymization checklist and safety rules before committing any new snapshot.
