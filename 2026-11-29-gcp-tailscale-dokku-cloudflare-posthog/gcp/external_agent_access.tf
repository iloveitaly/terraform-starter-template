# isolate the external-service agent host and permit only Google IAP recovery ingress
resource "google_compute_network" "acme_external_agent" {
  name = local.external_agent_vm.name
  # auto mode delegates regional subnet ranges to Google, matching the app VM's network structure
  # https://docs.cloud.google.com/vpc/docs/vpc#subnet-ranges
  auto_create_subnetworks = true
  depends_on              = [google_project_service.acme_compute_api]
}

resource "google_compute_address" "acme_external_agent_public_ipv4" {
  name         = local.external_agent_vm.name
  labels       = local.external_agent_labels
  address_type = "EXTERNAL"
  ip_version   = "IPV4"
  region       = local.external_agent_vm.region
  depends_on   = [google_project_service.acme_compute_api]
}

# the existing project-level IAP IAM grant covers this host as well as the application VM
resource "google_compute_firewall" "acme_external_agent_iap_ssh" {
  name    = "${local.external_agent_vm.name}-iap-ssh"
  network = google_compute_network.acme_external_agent.name
  # Google's IAP TCP-forwarding range is defined in locals.tf with its source documentation
  source_ranges = [local.iap_tcp_forwarding_cidr]
  target_tags   = [local.external_agent_vm.name]
  allow {
    protocol = "tcp"
    ports    = ["22"]
  }
}

# allow the external agent VM's attached service account to call Vertex AI APIs via ADC
resource "google_project_iam_member" "acme_external_agent_vertex_user" {
  project    = var.project_id
  role       = "roles/aiplatform.user"
  member     = "serviceAccount:${google_service_account.acme_external_agent_tailscale.email}"
  depends_on = [google_project_service.acme_vertex_ai_api]
}

# no web ingress or Cloudflare tunnel: all other inbound traffic uses Google's implied deny
# https://docs.cloud.google.com/firewall/docs/firewalls#implied_rules
