# Manual 1Password setup

Manual 1Password work for the shared `infra/` deployment belongs here. The Tailscale Admin stores the company OAuth credential after creating it; the DevOps Engineer configures vault access, local authentication, SSH keys/bookmarks, and runtime handoffs. Provider setup, Google authentication, Tailscale policy, and deployment remain in their service guides.

## Vault and local access

1. Use the existing **Engineering Secrets** deployment vault, UID `vaultuuid00000000000000000`, as `OP_VAULT_UID`. The `OP_SERVICE_ACCOUNT_TOKEN` used for apply needs `read_items` and `write_items` on that vault. Use `just secrets_write-service-token` from the repository root if a write-capable service account token is needed. [1Password service accounts](https://developer.1password.com/docs/service-accounts/)
2. Run infrastructure commands through the guarded [Justfile](Justfile). Its `op run` resolves the backend credentials, encryption passphrase, and SSH public keys from the deployment vault for the OpenTofu process.
3. Sign in to and unlock the 1Password desktop app before using its SSH agent. The desktop app authorizes SSH signing, while the service account authenticates vault API calls.
4. Google uses local ADC and browser login. Follow [Google Cloud setup](gcp/google-cloud-manual-setup.md) for that authentication.

## Required existing items

These identifiers and field paths come from [the Justfile](Justfile), [root provider credentials](onepassword_secrets.tf), and [Worker inputs](cloudflare/onepassword_secrets.tf). Preserve the selected items and exact section/field names; creating a duplicate title does not redirect a UUID-based lookup.

| Item | Required field paths | Purpose |
| --- | --- | --- |
| Cloudflare credential, UUID `cfitemuuid0000000000000001` | `terraform-secrets/dns-api-token` | Cloudflare provider authentication |
| Same Cloudflare item | `terraform-state/terraform-state-access-key`, `terraform-state/terraform-state-secret-key` | R2 backend authentication |
| **Acme Corp Terraform Encryption Passphrase**, UUID `statepassuuid0000000000003` | `password` | Deployment state encryption |
| Account information, UUID `cfacctuuid0000000000000002` | `account-id` | Public Cloudflare account ID used by resources and the backend |
| **Acme Corp Tailscale Terraform**, UUID `tailscaleuuid0000000000006` | `oauth/client-id`, `oauth/client-secret` | Company tailnet API authentication |
| **Acme Corp GCP VM SSH Key**, UUID `appsshkeyuuid0000000000004` | Built-in `public_key` | Application VM administrator SSH access |
| External agent SSH Key, UUID `agentsshkeyuuid00000000005` | Built-in `public_key` | External agent VM administrator SSH access |
| GiveButter Webhook Signing Secret, UUID `givebutteruuid000000000008` | `terraform-secrets/webhook-signing-secret` | Webhook signature verification |
| PostHog, UUID `posthogappuuid000000000009` | `terraform-secrets/public-key` | Givebutter Worker's analytics binding |
| Meta, UUID `metapixeluuid0000000000010` | `terraform-secrets/conversion-api-token` | Givebutter Worker's conversion API binding |
| **PostHog Keys**, UUID `posthogkeysuuid00000000007` | `keys/terraform` | PostHog provider authentication |
| **BetterStack MyApp Logging**, UUID `betterstackuuid00000000011` | `logging-token` | Vector log ingestion |

Keep API credentials and backend secrets concealed. Account IDs, SSH public keys, and hostnames are public configuration. API permissions are defined in the relevant [Cloudflare](cloudflare/README.md) and [Tailscale](tailscale/tailscale-manual-setup.md#a3-create-the-terraform-oauth-credential) guides; storing a token in this vault does not grant it cloud permissions.

## Database backup credentials

The Cloudflare provider token in `terraform-secrets/dns-api-token` needs **Account > Account API Tokens > Edit** on the deployment account. OpenTofu creates the bucket-scoped backup token and passes its derived S3 credentials directly to Dokku. The Cloudflare provider stores the managed token value in state. [Cloudflare token creation](https://developers.cloudflare.com/fundamentals/api/how-to/create-via-api/)

## Hermes Cloudflare monitoring

OpenTofu manages the imported Cloudflare token and its Password item in the Engineering Secrets vault, both named **Cloudflare Tokens for Hermes Monitoring**. The existing **Cloudflare Internal Agents API Token** item (UUID `cfmonitoruuid0000000000012`) supplies the imported token's credential through an ephemeral read. Keep this source item available to OpenTofu while managing the imported token.

On Hermes, use the managed item's UUID. Read the token from `password` and the account ID from `cloudflare/account-id`. The item's write-only password keeps the imported credential out of plan and state. [1Password item schema](https://github.com/1Password/terraform-provider-onepassword/blob/v3.4.1/docs/resources/item.md#optional)

The token can read Workers Issues, Tunnel health, and account analytics for the deployment account. **Account Analytics Read** covers Stream viewing minutes on the same account the production job queries. [Tunnel status API](https://developers.cloudflare.com/api/resources/zero_trust/subresources/tunnels/subresources/cloudflared/methods/list/) · [Stream GraphQL Analytics](https://developers.cloudflare.com/stream/getting-analytics/fetching-bulk-analytics/)

For zones selected for DMARC monitoring, it can list zones, query aggregate DMARC reports and SPF/DKIM results through GraphQL, and inspect email authentication settings and DNS records. It can also read Security Center findings, zone settings such as Full (Strict) TLS and HSTS, and edge certificate status. [DMARC GraphQL datasets](https://developers.cloudflare.com/data-localization/metadata-boundary/graphql-datasets/) · [Cloudflare zone permissions](https://developers.cloudflare.com/fundamentals/api/reference/permissions/#zone-permissions)

## Store the Tailscale OAuth credential

The **Tailscale Admin** performs these steps after [creating the credential in Tailscale](tailscale/tailscale-manual-setup.md#a3-create-the-terraform-oauth-credential).

1. Create or update an item titled exactly **Acme Corp Tailscale Terraform** in the Engineering Secrets vault.
2. Add a section named **`oauth`** with these fields:

   | Field label | Value | Field type |
   | --- | --- | --- |
   | `client-id` | OAuth client ID | Text |
   | `client-secret` | OAuth client secret | Concealed/password |

3. Save the client secret immediately when Tailscale displays it. Keep this credential for subsequent Terraform runs; a short-lived API access token is not a replacement for the OAuth client secret.
4. Confirm the DevOps Engineer and the infrastructure service account can access the item. The root reads it ephemerally by UUID and supplies its fields directly to the Tailscale provider.
5. Return to [the A4 handoff](tailscale/tailscale-manual-setup.md#a4-store-the-credential-and-hand-off-to-the-devops-engineer). Exchange credentials through the vault rather than including secret values in the handoff message.

## Administrator and deployment SSH keys

1. Use the selected key for each host; both authorize Linux user **`deploy`**, with independent private keys:

   | Host | SSH Key item UUID | Justfile input |
   | --- | --- | --- |
   | `acme-app` (Tailscale) | `appsshkeyuuid0000000000004` | `TF_VAR_ADMIN_PUBLIC_KEY` |
   | `acme-external-agent` | `agentsshkeyuuid00000000005` | `TF_VAR_EXTERNAL_AGENT_ADMIN_PUBLIC_KEY` |

2. Confirm the service account can read each item's built-in `public_key`. The Justfile resolves only that field into the corresponding input above. Do not copy private keys into Terraform configuration, cloud-init, or Terraform item lookups.
3. In the desktop app, enable **Settings > Developer > SSH Agent** and make both keys available to the agent. Keep private keys in 1Password and authorize signing when prompted. See [SSH agent setup](https://developer.1password.com/docs/ssh/agent/).
4. Add `ssh://dokku@acme-app.tail000000.ts.net` to the separate Dokku deployment SSH Key item for local SSH. Before the first full Dokku plan, verify the matching deployment key is authorized for `dokku` on the host. [Dokku bootstrap](dokku/README.md#bootstrap)

The public key is expected in VM metadata and remote state. A normal 1Password item data source fetches the whole SSH Key item, including its private key. An ephemeral item avoids state storage but cannot populate the VM's persistent SSH metadata, so the field-scoped CLI lookup is deliberate. A public-key-only data source is requested in [provider issue #425](https://github.com/1Password/terraform-provider-onepassword/issues/425).

## SSH bookmarks and automatic key selection

Adding an `ssh://` text field creates a bookmark, but terminal SSH also needs the generated host-to-key configuration. Otherwise the agent can offer unrelated keys until the server reaches its authentication-attempt limit.

Before planning the Dokku module, configure `deploy@acme-app.tail000000.ts.net` to resolve to a single `IdentityFile` with a readable public key. OpenTofu uses `ssh -G` and `jc --ssh-conf` to resolve it, so `jc` must be on the operator's PATH. The [root Justfile](Justfile) exports `SSH_AUTH_SOCK` to the macOS 1Password socket.

1. After the VMs are created and enrolled, run `just _tofu output -json vm_connections` from `infra/`. Copy each host's `1p_connection_string` to a custom text field on its matching SSH Key item. Put agent bookmarks on `agentsshkeyuuid00000000005`. Move any agent URLs previously added to the application key so two items don't map the same host to different keys. Labels are optional. Use the variants below if you also connect by a short hostname or IP address.

   | Connection | Bookmark URL |
   | --- | --- |
   | Application VM over the company tailnet | `ssh://deploy@acme-app` |
   | External-service agent over the company tailnet | `ssh://deploy@acme-agents` |
   | Tailscale IP | `ssh://USERNAME@TAILSCALE_IP`, using the matching `vm_connections` values |
   | Full Tailscale DNS / shared device | `1p_connection_string` from `vm_connections` |

2. Save the item and confirm its entries appear under **Developer > View SSH Agent > Bookmarks**. Add a bookmark for each hostname or IP spelling you actually use; an IP bookmark does not configure a different Tailscale hostname.
3. Open **Settings > Developer > SSH Agent > Advanced** and enable **Generate SSH config files with bookmarked hosts**. This setting is off by default. 1Password generates `~/.ssh/1Password/config` and public-key files; private keys remain in the app.
4. Add this line at the top of `~/.ssh/config`, before broad `Host *` settings:

   ```sshconfig
   Include ~/.ssh/1Password/config
   ```

5. Keep the existing `IdentityAgent` configuration pointing to the 1Password agent. Do not manually edit its generated files; update the bookmark fields instead. Verify the effective selection locally, then connect:

   ```sh
   ssh -G deploy@acme-agents | rg '^(identityfile|identitiesonly|identityagent) '
   ssh deploy@acme-agents
   ```

   Expect `identitiesonly yes` and an identity file selecting this key. This does not replace verifying the server's host-key fingerprint or obtaining Tailscale access.

See [1Password's bookmark configuration instructions](https://developer.1password.com/docs/ssh/bookmarks/#ssh-bookmarks-config-file). The official Terraform provider v3.4.1 cannot manage SSH Key items, including their bookmark fields: its [item resource](https://registry.terraform.io/providers/1Password/onepassword/3.4.1/docs/resources/item) supports only login, password, database, and secure-note categories. Update SSH bookmarks manually in the app or with [`op item edit`](https://developer.1password.com/docs/cli/reference/management-commands/item/#item-edit); importing the SSH item is not a supported workaround.

## Terraform-managed items and manual handoffs

Terraform creates or updates the following items. Do not manually create substitutes for them; their owning resources belong to the shared deployment state.

| Generated item | Manual follow-up |
| --- | --- |
| **Acme Corp Tailscale GitHub NAME** | Copy `oidc/client-id` and `oidc/audience` into GitHub variables `TS_CLIENT_ID` and `TS_AUDIENCE`; follow [GitHub integration](tailscale/README.md#github-actions) |
| **Acme Corp VM Tunnel** | Retain `cloudflared/tunnel-token` for recovery |
| **Acme Corp Uptime Cloudflare Tunnel** | Use its `cloudflared` fields only for the separate uptime connector |
| **R2 Download Worker** | Its generated `authorization/jwt-security` value belongs to the download integration |
| **Acme Corp Postgres Read Only User** | Terraform sets the generated password on the PostgreSQL role and updates the concealed connection URL. Refresh saved consumer credentials after rotation. |

OpenTofu installs the VM tunnel token on the application host during apply and retains a copy in 1Password for recovery. The external-service agent has no Cloudflare connector. [Container guide](dokku/containers.md#first-start)

VM connection details are Terraform outputs, not generated vault items. The former **Acme Corp GCP Connection** and **Acme Corp External Agent Connection** resources have been removed; existing connection-only items are deleted on the next reviewed apply. Use [connection outputs](gcp/README.md#connection-outputs) to add SSH bookmarks on each host's selected SSH Key item manually after it is created.

## Rotation and Terraform state

1. When rotating a provider credential, update the selected existing item/field, verify the next operator-run plan, then revoke the superseded credential. Keep the Tailscale OAuth scopes and tag authority from [the Tailscale guide](tailscale/tailscale-manual-setup.md#a6-ongoing-console-administration).
2. When rotating an SSH key, coordinate the new public key's installation with private-key availability and bookmark updates before removing the working key. Editing a bookmark URL alone does not rotate the key or update VM authorization.
3. Ephemeral Cloudflare/Tailscale provider reads keep those fetched items out of new plans/state. The three Worker input-item reads, Worker bindings, generated tunnel credentials, and other managed secret fields remain stateful; historical snapshots can also retain secrets. See [the root's state and secret-handling decisions](README.md#secrets). Concealed fields and Terraform's `sensitive` marking do not themselves remove values from state.
