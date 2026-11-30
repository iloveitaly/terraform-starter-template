# enroll the application VM into the company tailnet using its Google identity
#
# Google signs short-lived identity tokens for the attached service account without requiring resource-access roles
# https://docs.cloud.google.com/compute/docs/instances/verifying-instance-identity

resource "google_service_account" "acme_app_tailscale" {
  project      = var.project_id
  account_id   = "${local.network_tag}-tailscale"
  display_name = "Acme Corp VM Tailscale identity"
  depends_on   = [google_project_service.acme_iam_api]
}

# only tokens from this service account can register persistent company servers
# https://tailscale.com/docs/features/workload-identity-federation
resource "tailscale_federated_identity" "acme_app" {
  description = "Acme Corp GCP server"
  issuer      = "https://accounts.google.com"
  subject     = google_service_account.acme_app_tailscale.unique_id
  scopes      = ["auth_keys"]
  tags        = var.tailscale_server_tags
}

# Tailscale maintains installation, service startup, retries, and Google identity-token discovery
# https://registry.terraform.io/modules/tailscale/tailscale/cloudinit/0.0.12
module "acme_app_tailscale_bootstrap" {
  source  = "tailscale/tailscale/cloudinit"
  version = "0.0.12"

  hostname       = local.acme_app_tailscale_hostname
  client_id      = "${tailscale_federated_identity.acme_app.id}?ephemeral=false&preauthorized=true"
  audience       = tailscale_federated_identity.acme_app.audience
  advertise_tags = sort(tolist(var.tailscale_server_tags))
  # ordinary OpenSSH preserves Dokku's authorized-key command handling
  enable_ssh = false

  # GCP user-data accepts plain multipart MIME rather than base64-encoded content
  base64_encode = false
  # preserve the package's StateDirectory; the module defaults to an absolute path systemd rejects
  tailscaled_flag_statedir = ""

  additional_parts = [
    {
      filename     = "host-config.yaml"
      content_type = "text/cloud-config"
      content      = file("${path.module}/cloud-init.yaml")
    },
  ]
}
