# Google Cloud manual setup

Two roles prepare this deployment: **GCP Admin** establishes account access and approvals; **DevOps Engineer** configures and operates Terraform. These are operator-run instructions; nothing has been authenticated or deployed by writing this guide.

The **GCP Admin** uses **devops@example.com** for account setup and recovery. The **DevOps Engineer** uses that same approved Google account for local browser login; no separate Google account is required for this setup. Terraform authenticates with **Application Default Credentials (ADC)** created by `gcloud auth application-default login`. We do not create or distribute Google service-account JSON keys. Existing 1Password access is still needed for Cloudflare, Tailscale, and deployment state.

Run OpenTofu from **`infra/`**, using its existing Justfile and R2 state. The `gcp/` directory is a child module.

Complete local ADC login and confirm access to both administrator SSH Key items before planning. The Justfile resolves their public keys. Check quota before applying.

The GCP Admin handles account activation, initial access grants, and approval decisions. We also keep the agreed one-time project creation and billing association manual, outside Terraform state; this is a workflow choice, not an ADC requirement. The handed-off project ID is pinned in [the root locals](../locals.tf). DevOps manages the configured resources inside that project, including API enablement, IAM, and approved organization-policy changes.

## GCP Admin

### Project reference

| Setting | Example value |
| --- | --- |
| Project ID | `acme`, pinned in the root configuration |
| Project number | `123456789012`, reference only |
| Linked billing account | `010000-000000-000000` |
| Approved Google account | `devops@example.com`, project Owner and Billing Account User |
| Credentials | Local user ADC; no downloadable service-account keys |

DevOps starts with section B and verifies C4A CPU quota in B5 before preparing a VM apply.

### A1. Make the credit-bearing billing account available

1. Sign into the [Cloud Console](https://console.cloud.google.com/) with the account authorized to administer company billing. Complete any required account registration, payment verification, credit redemption, or billing activation.
2. In **Billing**, confirm the billing account holding the company's credits, remaining balance, and expiration. Record the **billing account ID** and the account's status for the handoff. The GCP Admin links the application project to this account during A2; Terraform does not manage that association.
3. If Free Trial restrictions block the requested resources or quota increases, make the billing activation decision and complete any required account verification. Review [Google's trial and upgrade terms](https://docs.cloud.google.com/free/docs/free-cloud-features). The current VM is on demand; no reservation or annual commitment is part of this setup.

### A2. Create the project and confirm Google-account access

1. Using `devops@example.com`, open the Cloud Console's project selector and choose **New Project**, or confirm the intended existing project. Use a display name such as **Acme Corp** and record its exact **project ID**, which is distinct from the display name and numeric project number. Select the approved organization/folder if applicable. Create the project and, under **Billing**, link or verify its association with the credit-bearing account from A1. The project ID is permanent after creation. See [project creation](https://docs.cloud.google.com/resource-manager/docs/creating-managing-projects) and [linking project billing](https://docs.cloud.google.com/billing/docs/how-to/modify-project). Terraform will use the existing project without importing or recreating it.
2. Confirm `devops@example.com` has the project permissions below through its existing role or scoped grants. A project Owner already has broad authority; do not duplicate grants solely to match this table. If access is delegated later, these predefined roles describe the operations required by this configuration:

   | Role | Why this configuration needs it |
   | --- | --- |
   | Compute Admin — `roles/compute.admin` | Manage the VM, SSD, reserved IP, VPC, subnet, and firewall rules |
   | Service Account Admin — `roles/iam.serviceAccountAdmin` | Create and manage the VM's Google identity |
   | Service Account User — `roles/iam.serviceAccountUser` | Attach that identity to the VM through `iam.serviceAccounts.actAs` |
   | Service Usage Admin — `roles/serviceusage.serviceUsageAdmin` | Enable APIs and use the project for API quota |
   | Project IAM Admin — `roles/resourcemanager.projectIamAdmin` | Read and modify project IAM so Terraform can grant IAP recovery access |

3. These roles match the resources in this repository; they are a practical predefined-role bundle rather than a custom minimum-permission role. The signed-in Google user needs `iam.serviceAccounts.actAs` to attach the VM service account, supplied here through Service Account User. References: [Compute access](https://docs.cloud.google.com/compute/docs/access), [service account roles](https://docs.cloud.google.com/iam/docs/roles-permissions/iam), [Service Usage roles](https://docs.cloud.google.com/iam/docs/roles-permissions/serviceusage), and [project IAM roles](https://docs.cloud.google.com/iam/docs/roles-permissions/resourcemanager).
4. No Terraform deployment service account or downloadable key is needed. Terraform still creates the VM's separate Google service account for Tailscale enrollment; that machine identity uses short-lived Google tokens and does not require a private-key download. Routine runs do not need authority to create projects or change billing links.

### A3. Provide approvals and hand off

1. If organization restrictions block the deployment, approve or decline the requested exception and arrange the scoped authority needed to implement it. DevOps performs policy inspection and implements approved Terraform changes.
2. Send DevOps the target project ID, linked billing account ID, confirmed permissions, and the approved Google account email (`devops@example.com`). Arrange authorized browser sign-in and any account verification needed for local login. No Google JSON file or Google credential item in 1Password is part of the handoff. `admin_email` stays `devops@example.com` for human recovery.

## DevOps Engineer

### B1. Prepare the tools and existing infrastructure credentials

1. Confirm mise, `just`, the 1Password CLI, and OpenSSH are installed. [Infrastructure mise configuration](../mise.toml) declares OpenTofu and the Google Cloud CLI (`gcloud`). As a human operator, run `mise install` from `infra/` to install the declared tools before continuing. Review any resulting lockfile changes. Google login is a separate manual step below. [Google Cloud CLI setup](https://docs.cloud.google.com/sdk/docs/install)
   The gcloud tool declaration clears `PYTHONSAFEPATH` only during installation: the application's inherited `PYTHONSAFEPATH=1` prevents Google's installer from importing its sibling `bootstrapping` module. If an earlier attempt failed with that import error, retry `mise install` with the updated configuration. This uses mise's [tool-specific install environment](https://mise.jdx.dev/dev-tools/#common-tool-options).
2. Confirm the repository's existing environment provides `OP_SERVICE_ACCOUNT_TOKEN` and `OP_VAULT_UID`. The guarded Justfile resolves R2 and company Tailscale credentials through 1Password. Complete the [Tailscale handoff](../tailscale/tailscale-manual-setup.md) if those credentials are not available.
3. Ensure `infra/dev.tfrc` exists and points to the local Dokku provider binary. On a new Mac, copy `dev.tfrc.template`, adjust the binary path, and follow [the Dokku provider setup](../dokku/README.md). Keep using the root Justfile so this override and credential handling are active.

### B2. Confirm the project and account handoff

1. Confirm [the root locals](../locals.tf) pin `gcp_project_id = "acme"` and the project is still linked to billing account `010000-000000-000000`. The Google provider and GCP child module share this constant; there is no separate root `project_id` input. Project number `123456789012` is a reference, not the provider's project ID. No project import, project-creation resource, or billing-account input is needed for this deployment.
2. Confirm authorized sign-in access to `devops@example.com` and the permissions from A2. The DevOps Engineer uses this approved main account; a separate Google account is not required.
3. Keep the existing 1Password and backend credentials available for the rest of the shared root. They do not authenticate the Google provider.

### B3. Authenticate Google CLI and Terraform locally

1. Remove conflicting credential or token overrides from the local environment, including `GOOGLE_CREDENTIALS`, `GOOGLE_CLOUD_KEYFILE_JSON`, `GCLOUD_KEYFILE_JSON`, `GOOGLE_OAUTH_ACCESS_TOKEN`, and unintended `GOOGLE_IMPERSONATE_SERVICE_ACCOUNT` settings. `infra/mise.toml` pins `CLOUDSDK_CONFIG` (`~/.config/gcloud-acme`), `CLOUDSDK_CORE_ACCOUNT` (`devops@example.com`), and `CLOUDSDK_CORE_PROJECT` (`acme`). It sets `GOOGLE_APPLICATION_CREDENTIALS` to the ADC file under that config directory. [Google provider configuration](https://registry.terraform.io/providers/hashicorp/google/8.11.0/docs/guides/provider_reference)
2. Run the guarded setup from `infra/`:

   ```sh
   just setup
   ```

   `just setup` verifies both `gcloud` CLI token refresh and ADC token refresh (with quota project `acme`) inside the isolated `CLOUDSDK_CONFIG`. If either fails, it runs `gcloud auth login devops@example.com --update-adc --force` and `gcloud auth application-default set-quota-project acme`, then initializes the shared Terraform backend and providers. The quota project requires `serviceusage.services.use`, included in the A2 role bundle. [Terraform authentication](https://docs.cloud.google.com/docs/terraform/authentication) · [ADC login](https://docs.cloud.google.com/sdk/gcloud/reference/auth/application-default/login) · [Quota project](https://docs.cloud.google.com/sdk/gcloud/reference/auth/application-default/set-quota-project)
3. ADC stores a local user credential with a refresh token so it can obtain short-lived access tokens. It avoids distributing a service-account private key; it does not eliminate persisted local credentials. Keep the generated ADC file on the workstation, outside Git, Terraform inputs, and 1Password. If access is revoked or login expires, repeat the login flow as authorized. See [local ADC setup](https://docs.cloud.google.com/docs/authentication/set-up-adc-local-dev-environment).
4. Keep `local.gcp_project_id` pinned to `acme`. The provider uses that explicit target independently of the CLI default project or project environment variables. It does not pin the authenticated email: IAM permissions still determine access, and `admin_email` only selects the IAP recovery grant. With GCP disabled, no Google provider instance is initialized.

If a run fails with `invalid_grant` and `reauth related error (invalid_rapt)`, Google is requiring fresh user authentication before the local ADC refresh credential can obtain another access token. This is an authentication failure, not evidence of missing IAM roles or insufficient VM quota. See [Google's session-control explanation](https://developers.google.com/identity/protocols/oauth2#expiration).

1. Run the following locally from the shared root and choose **`devops@example.com`** in the browser. When token refresh fails, `just setup` runs `gcloud auth login devops@example.com --update-adc --force` to refresh both CLI and ADC credentials together.

   ```sh
   just setup
   ```

2. Once the token check succeeds, rerun `just apply` from the shared root and review the new plan before confirming. Existing state is retained; no import, state deletion, or service-account key is needed to recover from this authentication error.
3. If the error keeps recurring after fresh sign-in, ask the GCP Admin to inspect the company's [Google Cloud session-control policy](https://knowledge.workspace.google.com/admin/security/set-session-length-for-google-cloud-services). Running `gcloud auth login` without `--update-adc` refreshes CLI authentication only and does not replace Terraform's ADC file.

### B4. Prepare API access

1. Terraform enables Compute Engine, IAM, and IAP through [services.tf](services.tf), using the signed-in ADC identity. Service Usage and Cloud Resource Manager API availability remain bootstrap prerequisites outside the root's current resource declarations.
2. If API availability or permissions block a run, return the specific failure to the GCP Admin for bootstrap resolution. Routine Terraform runs require the authorized local ADC login from B3.
3. Console/gcloud diagnostics use the Google account authorized separately from ADC in B3; Terraform does not authenticate those tools on your behalf.

### B5. Check quota and project policy

1. Check **C4A CPU quota first** in project **`acme`**, region **`us-central1`**, before applying GCP. C4A has a separate CPU quota pool; a general CPU allowance alone is insufficient. In the Console, use **IAM & Admin → Quotas & System Limits**, filtered for Compute Engine and the C4A family, or inspect the project through authorized CLI/API tooling. Confirm all capacity below for **`us-central1` / `us-central1-b`**. Available quota means the limit minus existing usage:

   | Resource | Capacity needed for this VM |
   | --- | --- |
   | C4A CPUs | 2, plus any applicable all-region CPU quota |
   | VM instances | 1 |
   | Hyperdisk Balanced capacity | 125 GiB; quota name `HDB-TOTAL-GB` |
   | Hyperdisk Balanced IOPS | 3,000; quota name `HDB-TOTAL-IOPS` |
   | Hyperdisk Balanced throughput | 140; quota name `HDB-TOTAL-THROUGHPUT` |
   | Regional static external IPv4 addresses | 1, with capacity for one in-use external IP |

2. Google's [quota reference](https://docs.cloud.google.com/compute/resource-usage) notes that Free Trial accounts cannot request quota changes. If fewer than two C4A CPUs or any other required capacity are available, stop before applying GCP and coordinate a billing upgrade or quota increase with the GCP Admin. Quota approval does not guarantee physical capacity in a zone.
3. For an organization-managed project, confirm its policies permit this region, an external IPv4 address, service-account creation, and instance-metadata SSH keys. The current VM uses ordinary OpenSSH as `deploy`. Project metadata `enable-oslogin=TRUE` or an enforced OS Login policy conflicts with that key setup; request an approved resolution from the GCP Admin before applying. DevOps implements approved policy or metadata changes through Terraform where applicable; this root does not currently manage organization policy. See [Google's SSH access guidance](https://docs.cloud.google.com/compute/docs/instances/managing-instance-access).
4. After Compute API activation, run these optional read-only checks using the CLI login from B3:

   ```sh
   gcloud compute machine-types describe c4a-standard-2 --zone=us-central1-b --project=acme
   gcloud compute images describe-from-family ubuntu-2604-lts-arm64 --project=ubuntu-os-cloud
   ```

   They confirm the configured machine/image names, not available VM capacity. Quota inspection and increase requests belong to DevOps; escalate only account activation or approval requirements.

### B6. Prepare the SSH keys and local Terraform inputs

1. Complete administrator and deployment SSH key setup, including service-account access, the desktop SSH agent, and the Dokku deployment bookmark. The administrator key authorizes `deploy`. Ensure the deployment key is authorized separately for `dokku` before the first full Dokku plan. [SSH key setup](../manual-1password-setup.md#administrator-and-deployment-ssh-keys) · [Bookmarks](../manual-1password-setup.md#ssh-bookmarks-and-automatic-key-selection)
2. The guarded Justfile reads `ADMIN_PUBLIC_KEY` and `EXTERNAL_AGENT_ADMIN_PUBLIC_KEY` from 1Password. Do not copy those public keys into Terraform configuration. Both the installer and the Dokku provider use the local SSH agent for the administrator and deployment keys. [Input definitions](../variables.tf)
3. Project, location, VM size, and SSD settings are already configured: `acme`, Iowa `us-central1-b`, `c4a-standard-2` (2 ARM cores / 8 GiB RAM), and 125 GiB Hyperdisk Balanced SSD. The dedicated VPC uses Google's auto-mode subnets and address ranges; no subnet CIDR input is needed. The project ID, VM hostname, and location are shared with the root provider through [the root locals](../locals.tf). The `deploy` administrator username and Google firewall network tag live in [this module's locals](locals.tf); size and disk settings are in [vm.tf](vm.tf). SSH uses standard port 22, with no port input to configure.
4. `admin_email` is pinned to `devops@example.com` in [the root locals](../locals.tf). Terraform grants that account **IAP-secured Tunnel User** for recovery. Google IAM and Linux SSH keys are separate checks. If recovery later belongs to another account, include the additional Compute/SSH permissions described in [Google's IAP instructions](https://docs.cloud.google.com/iap/docs/using-tcp-forwarding).

### B7. Run the staged deployment when ready

1. After `just setup` has initialized the **existing root**, check it as a human operator from `infra/`:

   ```sh
   just _tofu validate
   ```

   Review the provider lockfile changes. Resolve authentication, quota, or policy failures before applying.
2. For fresh VMs, review and apply the initial provisioning plan with both Dokku modules excluded. The apply creates both hosts and enrolls them in Tailscale. For an existing enrolled application VM that still needs Dokku, proceed to step 4. [VM provisioning command](README.md#setup)
3. Join the Mac to the company tailnet and wait for cloud-init. Have the GCP Admin obtain the host-key fingerprint through a trusted Google Console SSH session, then pass the public fingerprint to DevOps:

   ```sh
   sudo ssh-keygen -lf /etc/ssh/ssh_host_ed25519_key.pub
   ```

   On the Mac, fetch the key over Tailscale and compare its fingerprint with the Console result:

   ```sh
   ssh-keyscan -t ed25519 acme-app.tail000000.ts.net > /tmp/acme-host-key
   ssh-keygen -lf /tmp/acme-host-key
   ```

   After the fingerprints match, append the verified key to `~/.ssh/known_hosts` under `acme-app.tail000000.ts.net`, the name the Dokku installer uses. The Google VM name for console and IAP access is `acme-gcp`.
4. Follow [VM setup steps 5–9](README.md#setup). Apply with `-exclude=module.dokku` to install Dokku through the GCP module. The Dokku provider connects during planning, so run the full app plan once deployment SSH works. [Dokku bootstrap](../dokku/README.md#bootstrap)
5. Verify ordinary SSH over Tailscale and IAP recovery. Both VMs block direct public ingress. OpenSSH uses your key, and Tailscale's separate SSH server is disabled for Dokku compatibility.

### B8. Confirm readiness

1. Confirm the root pins project `acme` and its billing link points to `010000-000000-000000`. Confirm billing status, the approved Google login, and the human recovery email.
2. Confirm APIs, IAM permissions, C4A/disk/IP quota, and both Google CLI and ADC logins are ready.
3. Confirm the existing R2, 1Password, and Tailscale setup works and the SSH keys are available.
4. Continue with the operator-reviewed staged deployment. Google authentication setup does not itself create infrastructure.

### B9. Add the external-service agent host

1. No additional GCP Admin setup or service-account keys are needed. Reuse project `acme`, the approved Google login/ADC, and the shared root. Use the agent's own SSH Key item `agentsshkeyuuid00000000005` from [manual 1Password setup](../manual-1password-setup.md#administrator-and-deployment-ssh-keys). Terraform manages the new host's separate network, reserved IPv4, Google identity, and Tailscale enrollment trust.
2. Follow [the agent host deployment procedure](README.md#deploy-and-connect). Run `just _tofu init` to install its additional Tailscale bootstrap module before validating/planning. Expect eight agent resources, a Tailscale policy update, and the connection outputs replacing the two 1Password connection-item resources; review any existing application changes separately before applying.
3. The host uses `c4a-standard-2` with 2 ARM vCPUs, 8 GiB RAM, and a 50 GiB Hyperdisk Balanced boot SSD in `us-central1-b`. For a running x86 host, follow the [one-time replacement procedure](README.md#replace-the-existing-x86-agent). Complete [SSH bookmark setup](../manual-1password-setup.md#ssh-bookmarks-and-automatic-key-selection) and verify Tailscale SSH and IAP.
4. For more CPU/RAM, edit this host's `machine_type` as described in [the upgrade procedure](README.md#increase-cpu-ram-or-storage). Supported C4A size changes stop and restart the VM and reuse the same disk. The 50 GiB capacity includes Linux and the shared 8 GiB swap file.
