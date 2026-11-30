# enroll the external agent with its own Google identity and SSH-only server access
resource "google_service_account" "acme_external_agent_tailscale" {
  project      = var.project_id
  account_id   = local.external_agent_vm.name
  display_name = "Acme Corp external agent Tailscale identity"
  depends_on   = [google_project_service.acme_iam_api]
}

resource "tailscale_federated_identity" "acme_external_agent" {
  description = "Acme Corp external-service agent host"
  # Google signs the attached service account's identity tokens; no saved enrollment key is needed
  # https://docs.cloud.google.com/compute/docs/instances/verifying-instance-identity
  issuer  = "https://accounts.google.com"
  subject = google_service_account.acme_external_agent_tailscale.unique_id
  # auth_keys permits device enrollment using the federated identity
  # https://tailscale.com/docs/features/workload-identity-federation
  scopes = ["auth_keys"]
  # the shared server tag permits SSH; web and CI grants target the application tag
  tags = var.external_agent_tailscale_tags
}

# use the same maintained bootstrap module as the app VM rather than a custom installer
# https://registry.terraform.io/modules/tailscale/tailscale/cloudinit/0.0.12
module "acme_external_agent_tailscale_bootstrap" {
  source  = "tailscale/tailscale/cloudinit"
  version = "0.0.12"

  hostname = local.external_agent_vm.tailscale_hostname
  # persistent, preauthorized enrollment retains the device across reboots and CPU/RAM changes
  # https://tailscale.com/docs/features/workload-identity-federation
  client_id      = "${tailscale_federated_identity.acme_external_agent.id}?ephemeral=false&preauthorized=true"
  audience       = tailscale_federated_identity.acme_external_agent.audience
  advertise_tags = sort(tolist(var.external_agent_tailscale_tags))
  # ordinary OpenSSH uses the admin key from Google metadata, matching the application host
  enable_ssh = false

  # GCP user-data accepts plain multipart MIME rather than base64-encoded content
  base64_encode = false
  # preserve the package's StateDirectory; the module defaults to an absolute path systemd rejects
  tailscaled_flag_statedir = ""

  additional_parts = [
    {
      filename     = "host-config.yaml"
      content_type = "text/cloud-config"
      # share package preparation and the existing 8 GiB swap configuration with the app VM
      content = file("${path.module}/cloud-init.yaml")
    },
    {
      filename     = "hermes-config.yaml"
      content_type = "text/cloud-config"
      # provision Hermes prerequisites and non-sudo accounts before scripts run
      content = templatefile("${path.module}/hermes-cloud-init.yaml", {
        agent_public_key         = trimspace(var.external_agent_admin_public_key)
        hermes_internal_username = var.external_agent_bootstrap.hermes_internal_username
        hermes_external_username = var.external_agent_bootstrap.hermes_external_username
      })
    },
    {
      filename     = "zz-install-hermes.sh"
      content_type = "text/x-shellscript"
      # prefix with zz- so Tailscale enrolls in setup_tailscale.sh before Hermes downloads run
      content = var.external_agent_bootstrap.hermes_install_script
    },
  ]
}
