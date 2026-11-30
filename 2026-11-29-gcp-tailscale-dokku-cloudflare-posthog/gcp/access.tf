# allow Google-authenticated SSH recovery and the Retool database tunnel
#
# cloudflared reaches Dokku over loopback, so other ingress can rely on the VPC's default deny
# https://docs.cloud.google.com/firewall/docs/firewalls#implied_rules

# the Google IAP proxies provide recovery SSH when Tailscale is unavailable
# IAP means Identity-Aware Proxy: a Google-authenticated tunnel to the VM's SSH port
# the source range is Google's TCP-forwarding range, not the administrator's client IP
resource "google_compute_firewall" "acme_app_iap_ssh" {
  name    = "${local.network_tag}-iap-ssh"
  network = google_compute_network.acme_app.name
  # Google's published IAP TCP-forwarding range: https://docs.cloud.google.com/iap/docs/using-tcp-forwarding#create-firewall-rule
  source_ranges = [local.iap_tcp_forwarding_cidr]
  target_tags   = [local.network_tag]
  allow {
    protocol = "tcp"
    ports    = ["22"]
  }
}

resource "google_compute_firewall" "acme_app_retool_ssh" {
  name          = "${local.network_tag}-retool-ssh"
  network       = google_compute_network.acme_app.name
  source_ranges = var.retool_ssh_source_ranges
  target_tags   = [local.network_tag]

  allow {
    protocol = "tcp"
    ports    = ["22"]
  }
}

# tunnel authorization is separate from the SSH key required by the guest operating system
# IAM means Identity and Access Management: permissions granted to a Google account
resource "google_project_iam_member" "acme_vm_iap_admin" {
  project    = var.project_id
  role       = "roles/iap.tunnelResourceAccessor"
  member     = "user:${var.admin_email}"
  depends_on = [google_project_service.acme_iap_api]
}
