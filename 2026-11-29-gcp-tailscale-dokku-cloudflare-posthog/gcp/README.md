# Acme Corp GCP

GCP provisioning is enabled by default for the application VM and the separate external-service agent VM, including their Tailscale enrollment, in project `acme`. Docker/Dokku provisioning remains disabled until the application host is reachable and its prerequisites are ready. Deployment is performed by a human operator through the shared root; enabling the module in code does not deploy it.

The project ID **`acme`** is pinned in [the root locals](../locals.tf) and shared by the Google provider and this module. Project number **`123456789012`** and billing account **`010000-000000-000000`** are reference values; Terraform does not manage the project or billing association. The approved account is **`devops@example.com`**, with project Owner and Billing Account User. No downloadable service-account keys or Google credential items are used.

Before applying GCP, follow [B5](google-cloud-manual-setup.md#b5-check-quota-and-project-policy) and confirm at least two available C4A CPUs in `us-central1`.

## Decisions and rationale

1. **Use the Google credits already available.** Existing GCP credits drove the provider choice. This was not a search for the cheapest VPS across providers. Iowa was selected for its low US pricing; the chosen C4A size is an initial allocation rather than the result of production benchmarking.
2. **Keep PostgreSQL in the Dokku setup we understand and control.** The team already knows how this arrangement deploys and operates. Sharing the application's VM avoids a separate managed-database bill and is appropriate for the expected low traffic. In exchange, we own database patching, backups, and restore procedures. We are deliberately deferring Cloud SQL.
3. **Treat co-location performance as a hypothesis.** Keeping the application and PostgreSQL on the same host avoids a trip to a separate database server and may reduce request latency. We have not benchmarked it against a managed database; shared CPU, memory, and disk contention can offset that advantage.
4. **Budget disk space for a Docker image registry.** This VM is also intended to host an image registry, so capacity must cover retained registry images as well as PostgreSQL, Docker images/build cache, logs, the OS, and swap. Registry storage is a reason to allocate more space than a minimal web server needs. The current Terraform still specifies 125 GiB; a larger capacity and the registry service itself remain to be configured. Image retention and cleanup will matter when sizing the disk.
5. **Keep sizing flexible while protecting database availability.** On-demand compute avoids committing spend before the workload is measured. Spot interruptions are a poor fit for the single host carrying the database. A longer commitment can be revisited after sizing is established.
6. **Protect data during infrastructure changes.** Disk retention and deletion protection make an accidental VM replacement less likely to erase application data. They complement off-host backups; they do not provide a backup history or recover from logical database mistakes.
7. **Give memory bursts breathing room.** Swap provides headroom during temporary memory pressure before processes face out-of-memory termination. The requested 8 GiB is a starting allocation on the existing SSD, not additional RAM or a measured optimal size.
8. **Keep connectivity and recovery independent.** Public IPv4 supports outbound dependencies and the application VM's allowlisted Retool SSH tunnel. Tailscale provides routine private access, while IAP provides a recovery route if enrollment, the client, or tailnet policy fails.
9. **Use Google user login instead of distributing service-account keys.** Terraform uses Google's recommended Application Default Credentials (ADC), established locally through browser sign-in as `devops@example.com`. This avoids creating a long-lived service-account private key to share through 1Password and the associated key-rotation work. ADC still caches a user refresh credential locally; it obtains short-lived access tokens for API requests. The DevOps Engineer can use the approved main account without creating a separate Google account. The VM's attached service account remains a separate machine identity for Tailscale enrollment and needs no downloaded key. See [Google's Terraform authentication guidance](https://docs.cloud.google.com/docs/terraform/authentication).
10. **Keep project creation and billing as a one-time manual setup.** The GCP Admin creates or confirms the application project and links the credit-bearing billing account. The root pins its exact project ID as `local.gcp_project_id`; Terraform manages the configured resources inside that existing project. This keeps the current setup simple without adding project-lifecycle or billing management to the deployment. Manual creation is our workflow choice, not an ADC prerequisite. The explicit ID selects the deployment target independently of the CLI default project; it does not enforce an authenticated email or restrict IAM access to other projects. See [the manual setup instructions](google-cloud-manual-setup.md#a2-create-the-project-and-confirm-google-account-access).
11. **Delegate subnet allocation to Google.** The dedicated VPC uses auto mode because this deployment has no requirement for a specific private address range. Google creates regional subnets and chooses their IP ranges, and the VM selects its subnet from its zone. This avoids a manual CIDR and separate Terraform subnet resource; the tradeoff is having automatically created subnets in regions we don't currently use. Our explicit firewall rules and reserved public IPv4 remain independently managed. See [Google's auto-mode documentation](https://docs.cloud.google.com/vpc/docs/vpc#subnet-ranges).

12. **Keep external-service agents separate from the application and database.** The agent uses the same C4A size and ARM64 Ubuntu image as the app VM. Its own VPC, machine identity, and SSH-only Tailscale tag avoid giving agents the app host's network permissions. The agent has its own retained 50 GiB boot SSD.

## Resource naming and state

VM resources use application-specific Terraform labels so a second workload can have its own VM, disk, IP, and network without ambiguous `main` labels. Examples are `google_compute_instance.acme_app`, `google_compute_network.acme_app`, and `google_compute_firewall.acme_app_iap_ssh`. Project-wide API declarations retain their service names because additional VMs share those enabled APIs.

The application resource labels and references were renamed before GCP was first applied, so no move declarations were needed. Its first apply created supporting resources in `us-central1-a`, where VM creation failed because of C4A capacity; the boot disk was subsequently replaced in `us-central1-b`. Preserve these deployed resource addresses during further refactors. The external agent uses additional resource addresses and requires no state migration of the app resources.

## Bootstrap zone change

1. Target `us-central1-b` within the existing Iowa region. A temporary reservation allocated one `c4a-standard-2` there and was deleted afterward; capacity can change. The tested `-c` and `-f` zones reported insufficient capacity.
2. The operator-run apply replaced `google_compute_disk.acme_app_boot` in `-b`; a zonal disk cannot attach to a VM in another zone, so this was replacement rather than moving its contents. The regional IPv4, VPC, firewall rules, and machine identities retained their existing resources. Subsequent retries addressed another capacity stockout before SSH was confirmed working. See [Google's resource location constraints](https://docs.cloud.google.com/compute/docs/regions-zones/global-regional-zonal-resources).
3. The disk's `prevent_destroy` is restored to `true` in [vm.tf](vm.tf) now that SSH works. It was disabled only to replace the unused bootstrap disk during the zone change. VM deletion protection and boot-disk retention also remain enabled. See [OpenTofu lifecycle protection](https://opentofu.org/docs/language/meta-arguments/lifecycle/).

## C4A reservation and commitment exclusions

While [issue #1](https://github.com/acme-org/myapp/issues/1) is open, the root Justfile uses [c4a-exclusions.txt](c4a-exclusions.txt) to skip the reservation and commitment by default. Set `TF_CLI_ARGS_plan` or `TF_CLI_ARGS_apply` to override that command's arguments. An empty value clears the default exclusions. Use matching exclusions for plan and apply. For an apply of a saved plan, clear `TF_CLI_ARGS_apply` because the plan already records the selected changes. [OpenTofu planning options](https://opentofu.org/docs/cli/commands/plan/#planning-options)

## Reserve C4A capacity

The reservation holds two `c4a-standard-2` slots in `us-central1-b` for the app and agent VMs. Google bills reserved capacity at the applicable VM rate, including while a slot sits idle. [Google Cloud reservation billing](https://docs.cloud.google.com/compute/docs/instances/reservations-overview#billing)

1. Check available quota for the reservation. Google checks whether the zone has the requested capacity when creating the reservation.
2. Review the guarded root plan for the intended reservation change and check that it proposes no VM replacements. Apply through the root's usual operator workflow.
3. In Compute Engine's **Reservations** view, verify that `acme-c4a-capacity` shows the intended number of slots in use. Existing matching VMs can consume the reservation automatically. [Reservation consumption](https://docs.cloud.google.com/compute/docs/instances/reservations-consume)

## Commit to one year of C4A usage

The resource-based Committed Use Discount covers 4 C4A vCPUs and 16 GiB of memory in `us-central1`, the combined compute of the app and agent VMs. At Iowa list prices and 730 hours per month, eligible compute costs about $131 per month on demand or $86 with this commitment. Disk, IP, and network charges are separate. The contract runs for one year with auto-renewal disabled. Google bills the commitment throughout the term, including during idle periods. [Iowa VM pricing](https://cloud.google.com/products/compute/pricing/general-purpose) · [Commitment terms](https://docs.cloud.google.com/compute/docs/instances/signing-up-committed-use-discounts)

1. Confirm billing eligibility and secure quota for one commitment and four committed C4A CPUs in `us-central1`. The project currently reports zero regional commitment quota. [Commitment quotas](https://docs.cloud.google.com/compute/resource-usage#commitments)
2. Review the guarded root plan for one regional commitment, then apply through the normal operator workflow when ready to purchase.
3. Check the commitment status and expiration in Compute Engine. Review usage before expiration to decide whether to purchase another term.

## GCP terms in this configuration

| GCP term | Plain-language equivalent |
| --- | --- |
| Project / project ID | Container for cloud resources, APIs, permissions, and a billing association / its permanent identifier, pinned in Terraform |
| Compute Engine instance | A virtual Linux server / VPS |
| `c4a-standard-2` | Server size: two ARM CPU cores and 8 GiB RAM |
| Google Axion | Google's ARM processor family used by C4A |
| Hyperdisk Balanced | Durable, network-attached SSD storage with separately configurable capacity and performance |
| NVMe | The disk interface presented to the VM; SSD describes the storage medium, while NVMe describes how it is accessed |
| Boot disk | The disk containing Linux, Docker images, Dokku, database files, and space budgeted for the planned image registry |
| Region / zone | Geographic hosting location / an isolated deployment area within that location; here, Iowa / `us-central1-b` |
| VPC / subnet | Private network / a range of private IP addresses inside that network |
| Reserved external address | A static public IPv4 address retained independently of the VM |
| IAP / IAM | Google's authenticated SSH tunnel / Google-account access permissions |
| Standard provisioning | Regular on-demand compute; Spot is discounted compute Google can interrupt |

Our disk is a 125 GiB network-attached SSD. The VM accesses it through NVMe; it is stored independently of the physical server running the VM. See [Google's Hyperdisk overview](https://docs.cloud.google.com/compute/docs/disks/hyperdisks).

Cloud-init configures an **8 GiB swap file** at `/swapfile` on that SSD, supplementing the VM's 8 GiB RAM. It consumes space within the existing 125 GiB disk and remains enabled after reboots. After bootstrap, verify it with `swapon --show` and `free -h`. This first-boot configuration does not retrofit swap onto an already initialized VM just by changing its metadata.

## External-service agent VM

The Terraform resource `google_compute_instance.acme_external_agent` creates GCP instance `acme-external-agent` with Tailscale hostname `acme-agents`. "External" describes agents working with external services, not a public web server. This host is independent of Dokku and serves its dashboards only over Tailscale.

| Setting | Value |
| --- | --- |
| Initial location | Iowa, `us-central1-b`; configured independently of the app VM in [locals.tf](locals.tf) |
| Machine | `c4a-standard-2`, 2 ARM vCPUs and 8 GiB RAM |
| Operating system | Ubuntu 26.04 LTS, ARM64 |
| Storage | One retained 50 GiB Hyperdisk Balanced SSD boot disk |
| Swap | The shared cloud-init configuration allocates 8 GiB within the boot disk |
| SSH | `deploy`, using its own 1Password SSH Key item `agentsshkeyuuid00000000005`, supplied by the root Justfile |
| Connectivity | Its own reserved IPv4, Tailscale workload-identity enrollment, and Google IAP SSH recovery |
| Tailscale identity | `tag:server` and `tag:acme-external-agent`, with SSH and HTTPS over the tailnet |
| Connection details | `vm_connections.acme_external_agent` in the shared root's Terraform output |

OS files, packages, the 8 GiB swap file, logs, and agent working data all count toward the same 50 GiB. Verify actual space after boot with `df -h /` and `swapon --show`.

### Replace the existing x86 agent

The C4A VM boots from a fresh ARM64 disk and keeps the agent's reserved IPv4 and Google service account. OpenTofu leaves the old `acme-external-agent-boot` disk detached in Google Cloud and drops it from state. Google still bills for its storage until it is deleted. [Google's architecture and disk requirements](https://docs.cloud.google.com/compute/docs/troubleshooting/troubleshooting-arm-vms) · [OpenTofu removal behavior](https://opentofu.org/docs/language/resources/syntax/#removing-resources)

1. Confirm C4A quota for another two vCPUs in `us-central1`. The type is offered in `us-central1-b`, but actual capacity is checked when Google creates the replacement.
2. Clear deletion protection on the running E2 VM before planning. The new agent VM also has deletion protection disabled per the current configuration.

   ```sh
   gcloud compute instances update acme-external-agent \
     --project=acme --zone=us-central1-b --no-deletion-protection
   ```

3. Review a fresh `just _tofu plan` from `infra/`. Expect an agent VM replacement, creation of its ARM64 disk, and removal of the old disk from state without deletion. Retire the old agent node from the Tailscale **Machines** page immediately before `just apply` so the replacement can enroll under the same hostname.
4. After enrollment, read `vm_connections` again. Verify the new SSH host key through a trusted Google connection before updating `known_hosts`, then test Tailscale SSH and IAP. The new boot image generates a new host key.

### Deploy and connect

For an existing x86 agent, use the [replacement procedure](#replace-the-existing-x86-agent) first.

1. From the existing `infra/` root, run `just _tofu init` to discover the additional Tailscale bootstrap module, then `just _tofu validate` and `just _tofu plan`. The shared root always manages both VMs.
2. Review eight new managed resources for the agent, the company Tailscale policy update, and the connection-output change. The two generated 1Password connection-item resources have been removed; an existing item appears as a deletion on the next plan. Existing VM, disk, IP, and Cloudflare resources should not require replacement. Use `just apply` for the reviewed shared-root plan; no separate state or Justfile is needed.
3. Read `vm_connections` after cloud-init enrollment, then follow [manual SSH bookmark setup](../manual-1password-setup.md#ssh-bookmarks-and-automatic-key-selection) on the agent's own administrator key. Outputs replace generated 1Password connection items.
4. Connect from the company tailnet with `ssh deploy@acme-agents`. An individual outside that tailnet needs an accepted share invitation for this node and its full MagicDNS hostname. Google IAP recovery uses `gcloud compute ssh deploy@acme-external-agent --project=acme --zone=us-central1-b --tunnel-through-iap` with the approved Google CLI login.
5. Verify `sudo cloud-init status --long`, `tailscale status`, disk space, swap, and SSH through both Tailscale and IAP. Direct public ingress is blocked.

Cloud-init creates the Hermes users and runs the shared installer at first boot. The [agents module](../agents/README.md) handles SSH provisioning and vault credentials on the running VM.

### Increase CPU, RAM, or storage

1. Change `machine_type` on `google_compute_instance.acme_external_agent` in [external_agent.tf](external_agent.tf). `allow_stopping_for_update=true` lets the provider stop, resize, and restart the same VM. Expect downtime and review the plan for an in-place machine-type update. The boot disk, reserved IPv4, and Tailscale device state are retained. See [Google's machine-type change procedure](https://docs.cloud.google.com/compute/docs/instances/changing-machine-type-of-stopped-instance).
2. To increase storage, raise the boot disk's `size`. Verify the disk and filesystem afterward with `lsblk` and `df -h /`. The disk's `prevent_destroy` guard blocks accidental replacement, including changes that would move it to another zone. [Hyperdisk resizing](https://docs.cloud.google.com/compute/docs/disks/resize-hyperdisk)

The agent's Google service account has no resource-access IAM roles. Its Tailscale trust accepts only that service account's identity, and the company policy grants neither app deployment CI access to this host nor this host access to the app VM's private services. Normal outbound internet access supports external API calls. The existing application VM's settings and resource addresses are preserved.

## Connection outputs

After applying from `infra/`, read both hosts' connection details:

```sh
just _tofu output -json vm_connections
```

The object has keys `acme_app` and `acme_external_agent`. Each contains `public_ip`, `tailscale_ip` (IPv4), `tailscale_dns_name` (full MagicDNS name), `username`, and `1p_connection_string` (the `ssh://` bookmark URL). The child module builds this output in [outputs.tf](outputs.tf), and [the root output](../outputs.tf) makes it visible through the shared Justfile. With GCP disabled before provisioning, it is an empty object.

Google assigns the public IP; cloud-init enrolls each VM into Tailscale, which assigns the tailnet addresses and DNS name. The native [`tailscale_device` lookup](https://registry.terraform.io/providers/tailscale/tailscale/0.30.0/docs/data-sources/device) runs after VM creation and waits up to ten minutes for enrollment. If enrollment fails, that lookup fails instead of displaying invented addresses; troubleshoot cloud-init/IAP and retry the apply. The existing OAuth credential's `devices:core` read scope permits this lookup. Retire stale nodes before reusing hostnames.

These connection values are public metadata and persist in remote state. No private key is included. The old **Acme Corp GCP Connection** and **Acme Corp External Agent Connection** items are no longer managed or created; existing connection-only items are deleted by the next reviewed apply. Copy `1p_connection_string` to the matching SSH Key item, as described in [manual 1Password setup](../manual-1password-setup.md#ssh-bookmarks-and-automatic-key-selection).

## Admin SSH key from 1Password

Follow [administrator and deployment SSH keys](../manual-1password-setup.md#administrator-and-deployment-ssh-keys) for each host's selected item, vault access, agent configuration, and provider limitations. The app and external agent VMs receive separate administrator public keys for `deploy` through the shared Justfile; private keys remain outside Terraform. [SSH bookmarks](../manual-1password-setup.md#ssh-bookmarks-and-automatic-key-selection) select the matching key for each host.

## Setup

Complete the DevOps section of [Google Cloud manual setup](google-cloud-manual-setup.md): the GCP Admin has handed off the existing project and billing association. DevOps signs in locally for both the Google CLI and ADC, then checks quotas and prepares SSH prerequisites. `gcloud` is declared in the inherited `infra/mise.toml`. The Terraform root targets the pinned project and does not create it or change its billing link.

1. Configure the company tailnet credentials following `../tailscale/README.md` and run `just setup` from the shared root to authenticate both `gcloud` CLI and ADC in the isolated `CLOUDSDK_CONFIG` directory, set the quota project, and initialize Terraform. Choose `devops@example.com` in the browser and confirm C4A quota before applying. The Justfile reads both hosts' public keys from their separate 1Password items. The project ID (`acme`) and `admin_email` (`devops@example.com`) are pinned in `locals.tf` for the IAP recovery grant.
2. For initial VM provisioning, apply from `infra/` with the installer and Dokku provider resources excluded:

   ```sh
   just apply -exclude=module.dokku \
     -exclude=module.gcp.module.acme_app_dokku_install
   ```

3. Wait for `sudo cloud-init status --wait`. The official Tailscale module installs and enrolls the VM using Google identity; cloud-init prepares basic packages and 8 GiB swap but does not install Docker, Dokku, or cloudflared.
4. Verify `tailscale ping acme-app.tail000000.ts.net`. Obtain the VM's SSH host fingerprint through a trusted GCP connection and record its verified key under that full name in `~/.ssh/known_hosts`. Google Cloud identifies the same VM as `acme-gcp` for IAP and other `gcloud` commands.
5. Make the administrator key for `deploy` available to the installer through the SSH agent. [SSH key setup](../manual-1password-setup.md#administrator-and-deployment-ssh-keys)
6. From the same root, initialize OpenTofu and apply with `-exclude=module.dokku`. GCP installs Docker Engine, Dokku 0.38.34, and the PostgreSQL and Redis plugins before the first full Dokku plan. [Dokku bootstrap](../dokku/README.md#bootstrap)
7. Verify the authorized deployment key works for `dokku@acme-app.tail000000.ts.net`. Review and apply the full root to configure the host and start the containers. [Container first start](../dokku/containers.md#first-start)
8. Verify that the auxiliary containers are running and cloudflared has connected to the tunnel.
9. Initialize the application schema manually and deploy the ARM64 image. Cloudflare handles browser HTTPS. Verify Tailscale SSH and IAP recovery.

IAP recovery uses `gcloud compute ssh deploy@acme-gcp --zone us-central1-b --tunnel-through-iap`. `infra/mise.toml` pins `CLOUDSDK_CONFIG`, `CLOUDSDK_CORE_ACCOUNT`, and `CLOUDSDK_CORE_PROJECT` for the CLI and points `GOOGLE_APPLICATION_CREDENTIALS` at the ADC file in that same isolated config.

Serial console is disabled initially. Enable instance metadata `serial-port-enable=true` when needed; console login requires a local account password prepared through setup SSH. If the OS cannot boot, use a rescue VM and the retained boot disk.

Production DNS, data, and existing R2 downloads are untouched.

Remaining integration work before deployment:

1. As a human operator, run `just _tofu init -upgrade` from `infra/` to regenerate the provider lockfile, then review `validate` and `plan` before applying. Provider schemas were reviewed through the Terraform MCP; Terraform/OpenTofu has not been executed.
2. Provision the R2 backup credential, apply the daily backup and retention schedules, and verify the first backup. Failure notifications and a restore drill are still pending. [Dokku backup setup](../dokku/README.md#database-backups)
3. Apply the photo-upload bucket configuration and wire the generated production and test credentials into the backend environment. [Photo uploads](../cloudflare/README.md#photo-uploads)
4. Configure the console recovery password and parallel deployment environment overlay. The installer configures bounded Docker logs; test backup restores and log retention before production use.
5. Test Tailscale, IAP, bootstrap, ARM images, tunnel health, browser HTTPS, secure cookies, and application health before publishing the app.

## Provider schema review

The Terraform MCP public registry documentation was checked for Google 8.11.0, Cloudflare 5.29.0, 1Password 3.4.1, and aaronstillwell/Dokku 0.5.3. Provider version constraints live only in the root `providers.tf`; child modules declare provider sources and inherit the root configuration.

1. Google: reviewed instance, disk, VPC, subnet, static address, firewall, API enablement, IAM member, provider configuration, and the version 8 upgrade guide. C4A uses an explicit gVNIC and the retained disk's documented self-link for boot attachment.
2. Cloudflare: reviewed R2 bucket, custom domain, CORS, and DNS record schemas.
3. Tailscale 0.30.0: reviewed native device lookup, enrollment waiting, address families, and the full DNS-name field through the Terraform MCP and provider source. GCP connection details are outputs rather than 1Password item resources.
4. Dokku: the root uses `aaronstillwell/dokku` with the local development override in `dev.tfrc`. The published 0.5.3 schema lacks the required networking/image features, so those fields were checked against the local fork source and generated documentation. The root Justfile activates the override; see `../dokku/README.md`.
5. The Dokku module configures the shared application network. Watchtower automatically updates the auxiliary containers. GCP installs Docker and Dokku.

The existing lockfile has deliberately not been edited manually. A later operator-run initialization must resolve the new versions and record their verified checksums. This is a documentation-based review, not a successful provider validation or deployment test.

## Web ingress

Google's authenticated IAP proxies can reach TCP 22 for recovery, and routine SSH uses Tailscale. The app VM also allows TCP 22 from the configured Retool Cloud outbound ranges for its [PostgreSQL tunnel](../dokku/README.md#retool-postgresql-tunnel). Google's implied ingress deny covers other direct public traffic to both VMs. [Google VPC implied rules](https://docs.cloud.google.com/firewall/docs/firewalls#implied_rules)

The dedicated remotely managed Cloudflare Tunnel is configured in [the sibling Cloudflare module](../cloudflare/app_vm_tunnel.tf); the existing uptime tunnel is independent. `app.example.org`, `geoip.example.com`, and `zips.example.com` are routed to this VM; unknown hostnames receive a 404. Application uploads and downloads continue to use R2 directly. Cloudflare API credentials need Account > Cloudflare Tunnel > Edit and Zone > DNS > Edit permissions. The token is present in Terraform state and 1Password; rotate it and update the environment file and recreate the container if it changes.

`local.production_app_hostname` in the root `locals.tf` is `app.example.org`. It supplies tunnel ingress, the application DNS record, upload CORS, and the Dokku app domain. The [Dokku installer](dokku_install.tf) keeps `app.example.com` as its global vhost after DNS retirement because changing it reruns Dokku provisioning.

The root shares the VM hostname and location with the configured providers; this module owns the administrator username and Google firewall network tag in [locals.tf](locals.tf). SSH uses standard port 22 without a shared input. Adding another public hostname does not require replacing the tunnel or VM.

The `example.com` apex and `www` hostnames redirect to `example.org`. Application DNS, including the tunnel CNAME, lives in [app_dns.tf](../cloudflare/app_dns.tf) on the `example.org` zone.

Cloudflare DNS targets the tunnel rather than the VM address; the public IP in `vm_connections` is for SSH setup and outbound identity. Keep Dokku's origin on HTTP. Browser HTTPS terminates at Cloudflare, avoiding a redirect back to an HTTPS port the tunnel does not serve.

Tailscale bootstrap uses the official `tailscale/tailscale/cloudinit` module v0.0.12 from `tailscale.tf`. It supplies multipart user-data to the VM, combining its maintained enrollment scripts with our host configuration. The local `cloud-init.yaml` prepares basic packages and the 8 GiB swap file. [dokku_install.tf](dokku_install.tf) installs Docker, Dokku, and plugins over administrator SSH, pinned to the upstream commit `6676fde46107b7390e5c7b551a8ae205d674d7c1` for Ubuntu 26.04 support. The deployment key is authorized separately. Follow the [container first-start steps](../dokku/containers.md#first-start) after installation.

The installer uses its Ubuntu 26.04 defaults (Docker 29.4.3 and containerd 2.2.5) and keeps Dokku pinned at 0.38.34. The older v0.1.0 tag does not include Ubuntu 26.04 support. The Terraform MCP registry search did not list this installer, so the current commit's variables, resource ordering, shared Ubuntu guard, runner, and outputs were checked directly from source. These are source checks, not an Ubuntu installation test.
