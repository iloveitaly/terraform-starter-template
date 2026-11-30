# Hermes agents

The agents module configures Hermes on the enrolled `acme-agents` VM over SSH. The shared OpenTofu root renders [the installer](install-hermes.sh) once for GCP cloud-init and the SSH provisioner. Both workflows install Hermes under each account and enable a per-user dashboard service.

The `hermes-external` login uses the same SSH key as `deploy`. Cloud-init creates it on first boot. On a running VM, `just apply` from `infra/` provisions it over Tailscale without a reboot. The provisioner needs the verified ECDSA host key in `~/.ssh/known_hosts` and a `deploy` 1Password bookmark for the full Tailscale hostname. If a new VM reaches this step before its key is trusted, verify and record the key, then rerun `just apply`.

Tailscale Serve connects directly to each dashboard on the VM's loopback interface and publishes it on the VM's MagicDNS hostname.

| Account | Dashboard path | Loopback port |
| --- | --- | --- |
| `hermes` | `/internal` | `9119` |
| `hermes-external` | `/external` | `9121` |

The dashboard services apply a local Hermes patch at startup so redirects, cookies, and assets use the configured prefix. Tailscale Serve strips the mount prefix before forwarding the request. [Hermes prefix support issue](https://github.com/NousResearch/hermes-agent/issues/91658)

Terraform creates **Acme Corp Hermes Internal Dashboard** and **Acme Corp Hermes External Dashboard** Login items in the Engineering Secrets vault. The first apply with these items replaces both dashboard passwords with the generated vault credentials. Terraform's Random provider generates each salt, and Python's standard library hashes each password with scrypt before SSH provisioning writes the verifier to `~/.hermes/dashboard-auth.env`. First boot uses a temporary verifier until the vault-backed credentials are installed. To rotate a vault password through Terraform, increment its `password_version` in [hermes_dashboard_credentials.tf](hermes_dashboard_credentials.tf) and apply again.

Run `hermes setup` as `hermes-external` to configure its model provider.
