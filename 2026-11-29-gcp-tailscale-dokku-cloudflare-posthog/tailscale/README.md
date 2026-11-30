# Company Tailscale

This child module defines the company's tailnet policy, MagicDNS, and GitHub Actions identities. It uses the existing `infra/` root, R2 state, and guarded Justfile. It has no separate backend, Justfile, or Terraform outputs. The company account is configured; infrastructure changes are applied by a human operator through the guarded Justfile.

For the complete Tailscale Admin and DevOps Engineer procedure, follow [the manual setup guide](tailscale-manual-setup.md).

Vault access, OAuth item storage, administrator SSH keys, and host bookmarks are documented in the shared [manual 1Password setup](../manual-1password-setup.md).

## Decisions and rationale

1. **Keep company access independent of personal ownership.** A dedicated company tailnet separates infrastructure policy and machine ownership from the Mac's personal Tailscale account. Company API credentials also work independently of which tailnet the Mac is currently using.
2. **Make replacement VMs enroll without manual secrets.** Google workload identity lets the VM prove its identity and obtain enrollment credentials automatically. This avoids manually replacing expired or consumed auth keys on rebuilds. Persistent enrollment and the retained boot disk preserve the node's identity across normal reboots.
3. **Preserve Dokku's SSH command handling.** Ordinary OpenSSH honors the authorized-key restrictions used by Dokku deployments. Tailscale supplies the private transport while its separate SSH server stays disabled. IAP remains an independent recovery path when Tailscale is unavailable.
4. **Express access by purpose instead of IP address.** Tags let rebuilt servers and temporary CI runners inherit the appropriate policy. Server users receive the intended ports; CI receives SSH access without database access. The bootstrap tag owns enrollment tags without granting network access itself. Terraform owns the whole company policy so access rules remain reviewable together.
5. **Keep collaborator access on his own tailnet.** Declarative sharing references a group containing `contractor@partner.example.net` in his tailnet, so current and replacement servers inherit SSH access through our tags without per-node invitations or account switching. His tailnet controls membership in that group; our policy controls destination servers and ports. Linux and Dokku SSH authorization remain separate requirements.
6. **Avoid reusable Tailscale credentials in GitHub.** OIDC ties runner enrollment to the selected repository and branch, giving short-lived CI nodes their own restricted identity. Public client IDs and audiences can be stored as workflow variables; a long-lived OAuth secret is unnecessary in GitHub.

## Access model

Tag names are defined once in the root locals. The root passes `tailscale_tags` to this module for policy and CI enrollment. It passes `server` with `application` to GCP for the app and `server` with `external_agent` for the agent. Each host's enrollment trust and advertised tags share the same input. Google firewall network tags are independent of these Tailscale tags. [Root locals](../locals.tf) · [Module inputs](../modules.tf)

| Identity | Purpose | Network permission |
| --- | --- | --- |
| Company tailnet admins | Human administration | TCP 22 to company servers |
| `group://partner/acme-operators` | Approved collaborator on his own tailnet | TCP 22 to `tag:server` and `tag:acme-external-agent` |
| `tag:server` | Shared identity for both VMs | Receives TCP 22 from admins, accepted individual share recipients, and the external operator group |
| `tag:acme` | Application VM | Receives TCP 80 and 443 from admins and accepted individual share recipients, and TCP 22 from admins and CI |
| `tag:acme-external-agent` | External-service agent host | Receives TCP 22 only from admins and accepted individual share recipients; no web or deployment CI access |
| `tag:ci` | Ephemeral GitHub deployment runners | TCP 22 to application servers; no access to the external agent |
| `tag:terraform` | Bootstrap API credential's tag ownership | Owns the server/CI tags; no network access |

`autogroup:admin` includes tailnet owners and admins, so the policy doesn't assume your Google account email is also your Tailscale identity. Additional employees or outside collaborators need explicit policy grants. The GCP VM advertises both `tag:server` and `tag:acme`; CI retains SSH-only access through the latter tag. Individual device invitations are not created automatically. Ordinary OpenSSH and Dokku authorized keys still control login and deployment privileges; Tailscale SSH is disabled on the VM.

The external-service agent advertises `tag:server` and `tag:acme-external-agent`. It receives SSH only, since web and CI grants target the application tag. Its agent-specific tag keeps existing SSH access working before retagging and identifies the node in policy tests. It uses its own Google service account and federated enrollment trust.

For an already enrolled agent, apply the Terraform policy first. Then open **Machines → acme-agents → Edit tags** and add `tag:server` alongside `tag:acme-external-agent`. Cloud-init advertises both tags on fresh enrollment. [Tailscale tag editing](https://tailscale.com/docs/features/tags)

The policy uses grants rather than legacy ACL rules. The resource is named `tailscale_acl`, but it owns the entire tailnet policy. The included policy tests require app CI SSH access, reject CI access to HTTP, HTTPS, PostgreSQL, and Redis, reject CI access to the external agent, and reject agent access to the app's private services. Tests are validated by Tailscale during a later operator-run plan, not by this change.

## Company handoff and deployment stages

The root reads the OAuth item from Engineering Secrets through its ephemeral lookup.

| Setting | Value |
| --- | --- |
| Company | `example.com` |
| Tailnet ID | `T00000000011CNTRL` |
| MagicDNS suffix | `tail000000.ts.net` |
| Tailnet Lock | Disabled |
| Company owner | `devops@example.com` |
| Company member | `contractor@partner.example.net` |
| OAuth item | `Acme Corp Tailscale Terraform`, `oauth/client-id` and `oauth/client-secret` |
| Credential vault used by this root | Engineering Secrets, `vaultuuid00000000000000000` |

The company tailnet ID is pinned in [the root Tailscale provider](../providers.tf), independently of the Mac's active Tailscale account. OAuth authentication and read access to this company's policy and DNS preferences were verified. The initial policy has no custom rules to preserve. The configured policy replaces Tailscale's default unrestricted grants; ordinary members such as `contractor@partner.example.net` need an explicit grant or an appropriate role before accessing servers.

1. The shared root always manages Cloudflare, Tailscale, and the GCP project resources in `acme`. The company policy and MagicDNS preferences are already imported. Confirm access to both administrator SSH Key items and complete local Google ADC login and C4A quota checks before applying. [GCP setup guide](../gcp/README.md#setup)
2. Provision and enroll fresh VMs before installing Dokku. Once the app host is reachable, run the installer pass before the first full Dokku plan. [VM setup](../gcp/README.md#setup) · [Dokku bootstrap](../dokku/README.md#bootstrap)

For the selected stage, a human DevOps Engineer runs the following from `infra/`:

```sh
just _tofu init -upgrade
just _tofu plan
just apply
```

Review the full root plan before applying. No separate import command, backend, or Tailscale Justfile is needed. Providers/modules can still be downloaded during initialization even when their resource modules are disabled. OpenTofu provider `for_each` also omits the Google/Dokku provider instances while disabled, avoiding Google credential discovery and Dokku SSH connections. This uses the repository's OpenTofu CLI rather than HashiCorp Terraform. No Terraform/OpenTofu commands have been executed by the agent.

Company OAuth credentials remain in 1Password and are read through an ephemeral item in [the root secret lookups](../onepassword_secrets.tf). The root Tailscale provider consumes those values directly; no OAuth environment-variable exports or credential values in state are needed. The guarded Justfile still controls execution and supplies R2 backend bootstrap inputs. GCP and GitHub use workload identity federation rather than a saved enrollment auth key. Changing Terraform credentials does not switch the Mac's active Tailscale account.

## GitHub Actions

`github_deployments` defines exact repository and branch identities. The root currently trusts `acme-org/myapp` on `refs/heads/master`, matching the existing build workflow. Pull requests and other branches don't match that subject. Workflows using a GitHub environment have a different OIDC subject and need a corresponding explicit trust change.

Each identity's client ID and generated audience are stored in **Acme Corp Tailscale GitHub NAME** under `oidc/client-id` and `oidc/audience`. Copy these non-secret values into GitHub Actions variables `TS_CLIENT_ID` and `TS_AUDIENCE` for that repository. An integration step looks like:

```yaml
permissions:
  contents: read
  id-token: write

steps:
  - name: Join company tailnet
    uses: tailscale/github-action@v4
    with:
      oauth-client-id: ${{ vars.TS_CLIENT_ID }}
      audience: ${{ vars.TS_AUDIENCE }}
      tags: tag:ci
      ping: acme-app
  # load the separate Dokku deployment SSH key and verified host key before deploying
```

This is a configuration example, not an enabled deployment workflow. Pin the action to a reviewed commit when integrating it into the actual workflow. The action creates an ephemeral runner identity and cleans it up after the job. GitHub needs no OAuth client secret. The runner joins the company tailnet directly rather than accessing a device shared from a personal tailnet. CI remains prohibited from running Terraform by the existing Justfile guard.

## Share the server with an individual

The repository configures [declarative node sharing](https://tailscale.com/docs/features/declarative-node-sharing) with tailnet **`T00000000022CNTRL`**, aliased as `partner`. The collaborator supplied a receiving-side policy that exposes **`group:acme-operators`**, containing **`contractor@partner.example.net`**, to our company tailnet. Saving that policy and feature availability must be confirmed by each tailnet's admin; no live policy changes or access checks have been performed by the agent.

1. Confirm both tailnets have Declarative Node Sharing available under **Settings > General > Feature previews**, and his supplied policy is saved.
2. A human DevOps Engineer reviews and applies the existing root. Our policy accepts connections from his tailnet and grants `group://partner/acme-operators` TCP **22 only** to `tag:server` and `tag:acme-external-agent`. Current and future nodes with those tags are selected automatically; no per-machine invitation or account switching is required.
3. From his own tailnet, connect using each server's Tailscale IP or full MagicDNS hostname. Ordinary SSH still requires an authorized Linux or Dokku key. Verify both servers and confirm database/web ports are unavailable through this grant.
4. Revoke any superseded individual node shares after declarative SSH works. The retained `autogroup:shared` grants provide a separate invitation-based path, including TCP 80/443 on `tag:acme` until its corresponding share is revoked.
5. Revoke declarative access by removing the grant or trusted external-tailnet entry in our policy, or by having his admin remove him from the exposed group. Membership in his group controls who receives the grant; keep that group limited to the agreed individual.

For other people without a coordinated tailnet policy, ordinary [device sharing](https://tailscale.com/docs/features/sharing) remains available through the Machines console. The official provider has no individual invitation resource. Such invitations still require per-node acceptance and must be repeated for replacement nodes.

Neither sharing method opens the VM's public firewall or authorizes SSH keys. GitHub CI continues to enroll directly into the company tailnet using `tag:ci`; its access remains independent of this external group.

## GCP enrollment

`../gcp/tailscale.tf` creates a dedicated Google service account and trusts its immutable numeric ID as the OIDC subject. It grants no Google resource-access roles. The company policy is created before the VM. The official `tailscale/tailscale/cloudinit` module v0.0.12 installs Tailscale and runs enrollment using automatic GCP metadata token discovery, available in Tailscale 1.94+. Installation, retries, service startup, and registration scripts belong to that module rather than this repository. It explicitly selects a persistent, preauthorized node; the default for federated enrollment would be ephemeral.

The VM stores its device identity in `/var/lib/tailscale` on the retained boot disk. Normal applies and reboots do not enroll a new device. A fresh disk automatically enrolls a new device; a retained disk retains the existing identity. Retired devices with discarded disks must be removed from the Tailscale admin console; this configuration doesn't invent a Terraform-managed device resource for a node created at boot. Remove a retired node before reusing its hostname to avoid a name suffix.

Changing the company's federated identity or bootstrap script doesn't rerun first-boot cloud-init on an existing VM. Reconcile enrollment deliberately over IAP or another verified connection if changing tailnets. The public client ID and audience in VM metadata are not secrets.

The application VM uses `acme-app` in Tailscale and `acme-gcp` in Google Cloud. For an already enrolled VM, `sudo tailscale set --hostname=acme-app` updates MagicDNS on the existing node. The cloud-init configuration applies the same name on fresh installs. [Tailscale machine names](https://tailscale.com/docs/concepts/machine-names)

## Provider review

The Terraform MCP confirmed Tailscale **0.30.0** and Google **8.11.0** as the latest providers for this work. Reviewed the Tailscale provider, policy, DNS preferences, OAuth client and federated identity schemas, plus Google's service-account and VM attachment schemas. Company policy and federation use native official provider resources. VM bootstrap uses the official `tailscale/tailscale/cloudinit` module v0.0.12, whose inputs/output and implementation were checked through the Terraform MCP and tagged source. Its hashicorp/cloudinit dependency is pinned to 2.4.1 in the root; local child modules declare only provider sources. The existing lockfile remains unchanged until a human initializes the root. No Terraform, provider validation, policy/DNS mutations, or device enrollments were executed; OAuth authentication and policy/DNS reads were verified separately.

References: [official Terraform integration](https://tailscale.com/docs/integrations/terraform-provider), [workload identity federation](https://tailscale.com/docs/features/workload-identity-federation), [GitHub Action](https://tailscale.com/docs/integrations/github/github-action)
