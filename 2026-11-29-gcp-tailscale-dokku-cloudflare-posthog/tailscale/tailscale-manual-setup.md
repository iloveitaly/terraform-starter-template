# Company Tailscale manual setup

This guide assigns work to two people: the **Tailscale Admin** handles the company Tailscale web interface; the **DevOps Engineer** handles this repository, local tools, Google Cloud, SSH, and GitHub Actions. A **tailnet** is a Tailscale private network, separate from your personal account's network.

These are instructions for humans to run later. The Tailscale Admin has completed the company setup and supplied the A4 handoff. No VM has been provisioned or Terraform applied by the agent. All infrastructure uses the existing `infra/` root, R2 state, and guarded Justfile.

## Current handoff status

A1–A4 are complete. The company tailnet is **`T00000000011CNTRL`** (`example.com`), MagicDNS is **`tail000000.ts.net`**, and Tailnet Lock is disabled. There are no custom company policy rules to preserve. The OAuth item has been copied into the existing **MyApp** vault so the current service account can read it; its fields and OAuth policy/DNS read access have been verified.

The shared root manages GCP and Dokku. On a fresh host, complete VM enrollment before [Dokku bootstrap](../dokku/README.md#bootstrap). The existing company policy and MagicDNS preferences are already imported into shared state. Complete the [Google Cloud prerequisites](../gcp/google-cloud-manual-setup.md), including local ADC, the administrator public keys, and quota checks, before applying. Continue with B2–B3 for access checks, then verify access before sharing a VM. GitHub variables and workflow edits in B5 can be prepared after B1. A deployment connection test requires the VM.

The account `devops@example.com` is the owner; `contractor@partner.example.net` is a member. The current policy grants human server access through `autogroup:admin`, so ordinary membership alone does not grant server access.

## Order of work and handoffs

1. **Tailscale Admin:** complete A1–A4 and send the DevOps Engineer the handoff information. The only work outside Tailscale is storing the new credential in 1Password.
2. **DevOps Engineer:** complete B1–B3 to configure the repository, provision the VM, and verify access. Coordinate any required console approval or Tailnet Lock signing with the Tailscale Admin during enrollment. Send them the VM hostname and confirmation that enrollment has completed.
3. **Tailscale Admin:** complete A5 to verify both machines and coordinate declarative sharing with the individual's tailnet admin. Tell the DevOps Engineer when his receiving policy is saved and feature access is confirmed.
4. **DevOps Engineer:** complete B4 to authorize the individual's SSH key, then B5 for GitHub Actions integration.
5. **Both:** use A6 and B6 for ongoing administration, with the same ownership split.

| Change | Owner | Where |
| --- | --- | --- |
| Company accounts, roles, bootstrap tag, OAuth credential | Tailscale Admin | Tailscale web interface |
| Credential storage and initial handoff | Tailscale Admin | Existing 1Password vault |
| Policy, server/CI tags, MagicDNS, federated enrollment trusts | DevOps Engineer | Terraform in this repository |
| VM provisioning, local client, SSH keys, recovery | DevOps Engineer | Repository, workstation, and GCP VM |
| Individual sharing invitations and revocation | Tailscale Admin | Tailscale web interface |
| Deployment workflow, repository variables, deployment SSH secret | DevOps Engineer | Repository and GitHub settings |

## Tailscale Admin: Tailscale web interface

Complete A1–A4 before handing work to the DevOps Engineer. A5 waits until the DevOps Engineer provisions the VM. You do not need to edit repository files or run Terraform.

### A1. Prepare the company tailnet

1. Create or select the company tailnet in the [Tailscale admin console](https://login.tailscale.com/admin). Check the selected account before making changes; your browser login and your Mac's active Tailscale account are independent.
2. Give the person administering this infrastructure an **Owner or Admin** role. The current policy grants human access through `autogroup:admin`; an ordinary company member does not automatically receive server access.
3. From the console's **Settings > General** page, copy the company's tailnet ID. Also record its MagicDNS suffix, such as `example-company.ts.net`, from the DNS page. These are identifiers, not secrets.
4. Save a copy of the existing access policy. Terraform will own the **entire policy**, including rules for any other company machines. Send the policy copy and any rules that must remain to the DevOps Engineer. They will merge those rules into the repository before applying; importing does not merge policies.
5. Check whether Tailnet Lock is enabled. This configuration does not sign newly enrolled nodes for Tailnet Lock. If enabled, coordinate the required node signing with the DevOps Engineer before relying on automated enrollment.

### A2. Define the bootstrap tag

1. Open **Access controls** in the company console.
2. Add the following entry to the policy's existing `tagOwners` object, preserving its other entries and rules. If `tagOwners` does not exist, add the object:

   ```json
   "tagOwners": {
     "tag:terraform": ["autogroup:admin"]
   }
   ```

3. Save the policy. Only `tag:terraform` needs to exist at this point. Terraform will create `tag:server`, `tag:acme`, and `tag:ci` and make `tag:terraform` their owner before creating enrollment identities.

`tag:terraform` identifies the API credential's tag authority. It gives that credential permission to assign the child tags; it grants no network access and is not applied to the VM. This follows Tailscale's [parent-tag ownership pattern for OAuth clients](https://tailscale.com/docs/features/oauth-clients#generating-long-lived-auth-keys).

### A3. Create the Terraform OAuth credential

1. Open **Settings > Trust credentials**, select **Credential**, then **OAuth**. Give it a recognizable description such as `Acme Corp Terraform`.
2. Select the following scopes. Write includes read access for that operation:

   | Scope | Access | Purpose |
   | --- | --- | --- |
   | `policy_file` | Write | Manage the company policy and validate its tests |
   | `dns` | Write | Enable MagicDNS |
   | `federated_keys` | Write | Manage GCP and GitHub federated identities |
   | `auth_keys` | Write | Delegate enrollment permission to those identities |
   | `devices:posture_attributes` | Write | Required by Tailscale for policy write access |
   | `devices:core` | Read | Required by Tailscale for policy access |

3. For the tagged enrollment permission, select **`tag:terraform`**. Its ownership of the server and CI tags will allow delegation after Terraform installs the policy.
4. Generate the credential and copy both the **client ID** and **client secret** into 1Password immediately. The secret is shown only when created.

The scope names above follow the [trust-credential scope reference](https://tailscale.com/docs/reference/trust-credentials); the console may display friendlier labels. The [OAuth setup documentation](https://tailscale.com/docs/features/oauth-clients#setting-up-an-oauth-client) describes the credential creation flow.

### A4. Store the credential and hand off to the DevOps Engineer

1. Follow [Store the Tailscale OAuth credential](../manual-1password-setup.md#store-the-tailscale-oauth-credential) to save the client ID/secret in the existing vault and confirm access for the DevOps Engineer and service account. The exact item title, section, field labels, and field types are maintained in that shared guide.
2. Send the DevOps Engineer this completed handoff, with credentials shared through 1Password:

   | Handoff item | What to provide |
   | --- | --- |
   | Company tailnet ID | Exact ID from Settings > General |
   | MagicDNS suffix | Company's `.ts.net` suffix |
   | DevOps Engineer's company identity | Login and confirmation of Owner/Admin role |
   | Existing company policy | Saved copy and rules that must remain |
   | Tailnet Lock | Enabled/disabled; signing arrangements if enabled |
   | Terraform credential | Confirmation that the exact 1Password item/fields exist and are accessible |

3. Wait for the DevOps Engineer to confirm `acme-app` has enrolled before proceeding to A5.

Keep this OAuth secret: Terraform needs it on subsequent runs. It is separate from your Mac's device identity and from VM enrollment. The provider obtains short-lived API tokens from it automatically; do not copy an API access token into the item instead.

### A5. After VM creation: verify enrollment and share with the individual

The repository configures declarative sharing with **`contractor@partner.example.net`** through his tailnet **`T00000000022CNTRL`** and **`group:acme-operators`**. He supplied the receiving-side policy; the DevOps Engineer applies our corresponding policy. See [the sharing rollout steps](README.md#share-the-server-with-an-individual).

1. After the DevOps Engineer's handoff, find **`acme-app`** and **`acme-agents`** in the company **Machines** page. Confirm both are online, persistent, and approved. Both use `tag:server`. Confirm the app also has `tag:acme` and the agent also has `tag:acme-external-agent`. Coordinate any device approval or Tailnet Lock signing required by company settings.
2. Confirm Declarative Node Sharing is available under **Settings > General > Feature previews** in both tailnets. Have his admin confirm the supplied receiving policy is saved and its group contains only the intended individual.
3. Have the DevOps Engineer apply the Terraform policy. This gives the external group TCP **22 only** to both hosts and applies to future nodes with those tags. For an already enrolled agent missing `tag:server`, use **Machines → Edit tags** after the policy apply and add it alongside the existing agent-specific tag.
4. Provide each server's Tailscale IP or full MagicDNS hostname. He stays on his own account and tailnet, with no individual invitation or acceptance step. Short hostnames do not resolve across tailnets.
5. Arrange delivery of the individual's **public SSH key** and have the DevOps Engineer verify both SSH connections under B4. Network sharing does not authorize an SSH login.
6. After declarative access works, revoke any individual shares previously issued to him. Those separate invitations can preserve broader app-server access through `autogroup:shared`. That group receives TCP **22** on `tag:server` and TCP **80 and 443** on `tag:acme`. The agent remains SSH-only through either path.

Ordinary [device sharing](https://tailscale.com/docs/features/sharing) remains a fallback for other individuals without coordinated tailnet policies: invite each node through **Machines > Share**, verify the accepting identity, and repeat for replacement nodes. The official provider has no individual invitation resource. Declarative sharing is still alpha; follow [the current feature documentation](https://tailscale.com/docs/features/declarative-node-sharing).

These permissions do not create services or open public ingress. Dokku serves HTTP behind Cloudflare Tunnel. Neither sharing path grants PostgreSQL or Redis port access.

### A6. Ongoing console administration

1. **Remove an individual's access:** ask the DevOps Engineer to remove the declarative grant, or have his admin remove the user from the exposed group. Revoke any separate individual shares from each machine's Share dialog as well, then remove Linux or Dokku SSH authorization that is no longer needed.
2. **Replace the Terraform credential:** create a replacement with the same scopes and `tag:terraform`, update the existing 1Password fields, and notify the DevOps Engineer. Revoke the previous credential after the DevOps Engineer verifies a plan succeeds. This does not itself remove enrolled devices or their shares.
3. **Replace a VM:** after coordinating with the DevOps Engineer, remove the retired Tailscale node and verify the replacement's hostname and tags. Declarative grants select replacements by tag; individual fallback shares must be issued again because they belong to a node, not its hostname.
4. **Change company access requirements:** send the DevOps Engineer the desired change for `policy.tf`. After the bootstrap tag is created, ongoing policy, tag ownership, MagicDNS, and enrollment-trust changes belong in Terraform; console-only edits may be overwritten by a later apply.

## DevOps Engineer: Repository and infrastructure work

Begin after receiving the Tailscale Admin's A4 handoff. You own repository edits, Terraform execution, workstation setup, VM configuration, and GitHub configuration. The Tailscale Admin owns Tailscale console changes; request those through the handoffs above.

### B1. Configure and apply the existing Terraform root

1. Obtain the A4 handoff, confirm access to its 1Password item, and merge any required existing company rules into [policy.tf](policy.tf). Terraform replaces the entire company policy; import does not merge it.
2. Work from `infra/`, never from this child folder. Complete [vault and local access](../manual-1password-setup.md#vault-and-local-access) and confirm the required R2/Cloudflare items from that guide, plus the local Dokku provider development override described in [the Dokku README](../dokku/README.md). Do not replace required environment variables with temporary values.
3. The root pins the company tailnet ID in [the Tailscale provider](../providers.tf), and project `acme` and `admin_email` (`devops@example.com`) in [locals.tf](../locals.tf). The Justfile reads both administrator public keys from their separate 1Password SSH Key items. Complete ADC and C4A quota checks. [Google setup guide](../gcp/google-cloud-manual-setup.md#b3-authenticate-google-cli-and-terraform-locally)

4. When ready to initialize the infrastructure, run these commands as the DevOps Engineer from that root:

   ```sh
   just _tofu init -upgrade
   ```

   The policy and DNS preferences are already tracked in this root's existing state; no import step is needed. Only when bootstrapping a replacement state, import `module.tailscale.tailscale_acl.acme_access_policy` with ID `acl` and `module.tailscale.tailscale_dns_preferences.acme_magic_dns` with ID `dns_preferences` before applying policy changes. See the [policy resource](https://registry.terraform.io/providers/tailscale/tailscale/0.30.0/docs/resources/acl) and [DNS preferences resource](https://registry.terraform.io/providers/tailscale/tailscale/0.30.0/docs/resources/dns_preferences) import documentation. Review the provider lockfile changes from initialization.

5. Review the plan, including GCP, Cloudflare, 1Password, and Tailscale changes. The Cloudflare resource moves are already recorded in state. Confirm the plan targets the company tailnet and preserves any company policy rules you need. The provider checks policy syntax and the included CI access tests during planning.
6. Use the [VM provisioning command](../gcp/README.md#setup) for fresh VMs. Use `just apply` for an enrolled VM with Dokku already bootstrapped.

After VM enrollment, proceed to B2–B4 and follow [Dokku bootstrap](../dokku/README.md#bootstrap) before the first full Dokku apply. The public tunnel gets a live connector when the Compose stack is enabled. Use the shared root's guarded Justfile for all OpenTofu commands.

### B2. Connect the Mac to the company tailnet

Connect the Mac to the company tailnet before using SSH to administer the VMs.

1. In the Mac's Tailscale menu, open **Settings > Accounts > Add Account** and authenticate with the company identity. Your personal account can remain saved.
2. Select the company account as the active account. Ask the Tailscale Admin to complete any company device/user approval required for this Mac. Keep it as a user-owned device so `autogroup:admin` applies; do not give the Mac a server tag.
3. Confirm the active account with:

   ```sh
   tailscale switch --list
   tailscale status
   ```

Only one account is active for network traffic at a time. Switching back to the personal account does not remove the company account, but company-only hostnames and access will no longer be available. See [fast user switching](https://tailscale.com/docs/features/client/fast-user-switching). Terraform's OAuth credential does not switch the Mac's active account.

### B3. Verify VM access and hand back to the Tailscale Admin

Complete the VM apply before testing access.

The VM enrolls using its attached Google service account and a short-lived Google identity token. Terraform creates the corresponding Tailscale trust. No VM auth key, OAuth secret, downloaded Google service-account key, or browser login on the VM is required. See [workload identity federation](https://tailscale.com/docs/features/workload-identity-federation).

1. From the company-connected Mac, wait for the VM to become reachable. If company settings require console approval or Tailnet Lock signing, ask the Tailscale Admin to complete that part of A5 now:

   ```sh
   tailscale ping acme-app
   ```

2. Obtain and verify the VM's SSH host key through a trusted GCP connection. Record it under the full Tailscale host name `acme-app.tail000000.ts.net` in `~/.ssh/known_hosts`. A key obtained only with `ssh-keyscan` still needs independent fingerprint verification.
3. Load the matching admin private key into your SSH agent, or use your configured key explicitly, then connect:

   ```sh
   ssh deploy@acme-app.tail000000.ts.net
   ```

4. On the VM, confirm bootstrap finished and inspect the enrolled identity:

   ```sh
   sudo cloud-init status --wait
   sudo tailscale status
   ```

5. Send the Tailscale Admin the hostname **`acme-app`**, its full MagicDNS hostname, and confirmation that enrollment and SSH work. Ask them to complete A5, including verifying tags and coordinating the declarative-sharing access check. Include the agent host's connection details after it enrolls.
6. Continue with the [GCP setup guide](../gcp/README.md#setup) to install Dokku through GCP, then configure apps. Leave Compose and Cloudflare Tunnel's connector disabled for this rollout. Verify both ordinary SSH over Tailscale and the IAP recovery connection in B6.

Tailscale supplies the private network connection. Ordinary OpenSSH still checks authorized keys; Tailscale SSH is disabled. Dokku's `dokku` user uses its separate deployment key after installation.

### B4. Authorize and verify the individual's SSH access

1. After both tailnet policies are configured and applied, obtain the individual's public SSH key and decide which account they should use: a Linux account for shell access or Dokku's deployment user for deployments.
2. Authorize that public key for the intended account using the server's existing SSH/Dokku key management. Give the individual the username and verified server host fingerprint. Never send them the Terraform OAuth secret or another person's private SSH key.
3. Have the individual connect from their own tailnet using each server's full MagicDNS hostname or Tailscale IP. Verify SSH works on both hosts; after superseded individual shares are revoked, confirm the declarative grant provides no web or database access.
4. When declarative or individual access is revoked, remove the corresponding SSH authorization if it is no longer needed. Network sharing and SSH key authorization are separate access controls.

Our declarative grant is managed in `policy.tf`; his admin controls the exposed group's membership in the other tailnet. The company Tailscale Admin coordinates feature access and any separate individual shares in A5.

### B5. Connect GitHub Actions

1. After the initial apply, open **Acme Corp Tailscale GitHub acme_app** in 1Password. Terraform creates this item with `oidc/client-id` and `oidc/audience` fields.
2. In GitHub repository **acme-org/myapp**, open **Settings > Secrets and variables > Actions > Variables** and add:

   | Variable | 1Password field |
   | --- | --- |
   | `TS_CLIENT_ID` | `oidc/client-id` |
   | `TS_AUDIENCE` | `oidc/audience` |

3. Add the Tailscale integration shown in [README.md](README.md#github-actions) to the deployment workflow. It uses `tailscale/github-action@v4`, those two variables, `tag:ci`, and `id-token: write`. Pin the action to a reviewed commit when integrating it into the real workflow. Preserve the workflow's other required permissions.
4. Run deployments from **`refs/heads/master`**, the exact branch trusted by the current Terraform configuration. A different branch, repository, pull request, or GitHub environment needs a corresponding trust change before it can enroll.
5. Configure the separate Dokku deployment SSH private key and verified host key in the workflow. Tailscale enrollment does not grant an SSH login by itself.
6. Verify a deployment job can SSH to `acme-app` as `dokku`. Its `tag:ci` identity is allowed TCP 22 to `tag:acme`; the policy denies CI access to web and database ports.

The [GitHub Action](https://tailscale.com/docs/integrations/github/github-action) exchanges GitHub's signed identity token for temporary enrollment and removes its ephemeral node after the job. The client ID and audience are public identifiers; GitHub needs no Tailscale OAuth secret. CI joins the company tailnet directly and does not use individual device sharing. This setup does not enable Terraform execution in CI.

### B6. Recovery and ongoing infrastructure work

1. **Tailscale unavailable:** use the retained Google IAP SSH path from a DevOps Engineer's Google-authenticated machine:

   ```sh
   gcloud compute ssh deploy@acme-gcp \
     --zone us-central1-b \
     --project acme \
     --tunnel-through-iap
   ```

   IAP requires Google IAM permission and a working SSH login independently of Tailscale. The Terraform configuration grants `roles/iap.tunnelResourceAccessor` to `admin_email`. Confirm the DevOps Engineer's remaining Compute Engine permissions and SSH key access during setup. [Google IAP SSH](https://docs.cloud.google.com/iap/docs/using-tcp-forwarding)

2. **Enrollment troubleshooting:** through IAP, inspect `sudo cloud-init status --long`, `sudo journalctl -u tailscaled`, and `/var/log/cloud-init-output.log`. Check the VM's attached Google service account and its Terraform-managed federated trust. Editing cloud-init or changing the trust does not rerun first-boot enrollment on an existing VM.
3. **Reboots and replacement:** normal reboots retain the device identity on the boot disk. A new disk enrolls a new node. Coordinate retired-node removal and replacement sharing with the Tailscale Admin through A6; changing a hostname does not transfer shares.
4. **Credential replacement:** after the Tailscale Admin updates the 1Password item, run a plan through the root Justfile and confirm success before asking them to revoke the previous credential.
5. **Policy maintenance:** edit `policy.tf` and review through the existing root workflow. Console-only policy edits can be overwritten by the next apply. Add explicit grants for employees who need access without being company admins.
6. **Device identity:** keep `/var/lib/tailscale` private and do not clone a running VM's Tailscale identity onto another active machine. It is persistent machine authentication material, not a reusable enrollment key to distribute.

### B7. Credential inventory

| Item | Stored where | Keep or discard? |
| --- | --- | --- |
| Terraform OAuth client ID and secret | Existing 1Password item | Keep; required for future Terraform runs |
| Mac Tailscale login/device identity | Managed by the local Tailscale client | Let the client retain it; do not copy it to the server |
| VM Tailscale identity | VM boot disk, `/var/lib/tailscale` | Retained across reboot; never share it |
| GCP/GitHub federated client IDs and audiences | Terraform configuration/state; GitHub identifiers also in 1Password | Retain as configuration; these are not secrets |
| VM enrollment auth key | No manually provisioned key | Nothing to save or supply |
| Linux admin and Dokku SSH private keys | DevOps Engineer's key storage/agent; deployment key in GitHub secrets when enabled | Keep private; separate from Tailscale credentials |
