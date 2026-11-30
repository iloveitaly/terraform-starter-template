# Cloudflare configuration

This is a child module of the [shared infrastructure root](../README.md). Run every OpenTofu command through the parent Justfile and existing R2 state. This folder has no separate backend, configured providers, or deployment commands; provider sources are declared here and version constraints remain in the parent.

## Scope

1. DNS, DreamHost email records, redirects, and the PostHog proxy target.
2. Givebutter, Sentry, private-download, and database-backup retention Workers keep their JavaScript alongside the OpenTofu definitions.
3. Public-upload and private-download R2 buckets, upload CORS, and custom domains. The root passes the [database-backup destination and sensitive credentials](r2_bucket_database_backups.tf) from this module to Dokku.
4. The application VM tunnel and independent uptime tunnel, including DNS and generated connector credentials.
5. Generated service hostnames and download-signing credentials published to 1Password. Worker input secrets use ordinary data sources in `onepassword_secrets.tf` because the official Worker's `secret_text` bindings cannot accept ephemeral values. This keeps secret management within the official provider, with those reads and bindings stored in state. The Cloudflare API credential is read ephemerally at the root because it configures the inherited provider.

## Configuration and state

Company naming, the shared application hostname, account/vault IDs, managed-item tags, and the upload domain arrive as module inputs. The account ID reuses the parent's Justfile bootstrap input, avoiding an ordinary read that would copy the entire Cloudflare 1Password item, including its API token, into state. The public ID still persists on resources; the API-token read stays ephemeral at the root. Cloudflare-specific public constants live in [locals.tf](locals.tf). Remaining deployment inputs come from the parent's guarded Justfile.

The parent calls this module as `module.cloudflare`. The shared state now records those module addresses for existing resources, random secrets, and generated 1Password items, so the completed move declarations have been removed. This state-only migration preserved remote resource identities; any remaining configuration changes still require a separate plan review and apply through the parent root.

Changing a Worker source path can trigger a new version and deployment in Cloudflare provider v5.29.0. Its replacement logic compares computed binding fields even when the JavaScript is identical. [Provider binding comparison](https://github.com/cloudflare/terraform-provider-cloudflare/blob/v5.29.0/internal/services/worker_version/custom.go#L485-L583)

Business decisions about R2, public HTTPS, tunnel ingress, and domain migration remain documented in the [root README](../README.md#cloudflare-decisions-and-rationale). Connector runtime configuration belongs to the sibling [container stack](../dokku/containers.md), and VM provisioning belongs to [GCP](../gcp/README.md).

Required credential items, backend fields, vault access, and generated-item handoffs are listed in [manual 1Password setup](../manual-1password-setup.md).

## DMARC monitoring

[DMARC Management](dmarc.tf) uses the root's Cloudflare DNS token to enable reporting for active zones with Cloudflare-hosted DNS. The [company record](email.tf) sends aggregate reports to the address returned by Cloudflare.

The [email authentication resources](email.tf) manage SPF, DKIM, and DMARC for both apex domains. OpenTofu publishes the DMARC TXT record for `example.org` in Cloudflare DNS with `p=none` and aggregate reporting to Cloudflare, EasyDMARC, and GlockApps.

Verify the product site's record with `dig +short TXT _dmarc.example.org` and check **Email → DMARC Management** in Cloudflare for incoming reports.

The API request runs on creation or replacement. If a zone is disabled outside OpenTofu, replace its request resource to re-enable it.

## Photo uploads

Dev, integration tests, and preview use `myapp-public-uploads-test`. Cloudflare expires its objects after seven days. Production uploads use `myapp-public-uploads`.

The backend env files reference the Terraform-managed 1Password items by UUID. Each item's `username` is its S3 access key ID and its `password` is its S3 secret access key.

| 1Password item | Backend env files |
| --- | --- |
| R2 Photo Uploads (production) | `env/production.backend.sh` |
| R2 Photo Uploads (test) | `env/not_production.sh`, `env/preview.sh` |

