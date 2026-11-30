# provision the C4A agent host with a retained ARM64 boot SSD

resource "google_compute_disk" "acme_external_agent_boot" {
  name   = "${local.external_agent_vm.name}-boot-arm64"
  labels = local.external_agent_labels
  zone   = local.external_agent_vm.zone
  # C4A needs a compatible network-attached SSD for its boot disk
  # https://docs.cloud.google.com/compute/docs/troubleshooting/troubleshooting-arm-vms#x86_to_arm_storage_type_error
  type = "hyperdisk-balanced"
  # the requested 50 GiB includes Linux, the shared 8 GiB swap file, and agent working files
  size = 50
  # provision the included baseline to avoid extra performance charges
  # https://docs.cloud.google.com/compute/docs/disks/hd-types/hyperdisk-balanced#baseline_performance
  provisioned_iops       = local.boot_disk_baseline.iops
  provisioned_throughput = local.boot_disk_baseline.throughput
  # the Axion CPU requires an ARM64 Ubuntu image, matching the application VM
  # https://docs.cloud.google.com/compute/docs/images/os-details#ubuntu
  image      = local.ubuntu_arm64_image
  depends_on = [google_project_service.acme_compute_api]

  # preserve agent work and the persistent Tailscale identity through deliberate VM changes
  lifecycle {
    prevent_destroy = true
  }
}

resource "google_compute_instance" "acme_external_agent" {
  name   = local.external_agent_vm.name
  labels = local.external_agent_labels
  zone   = local.external_agent_vm.zone
  # match the app VM's two ARM cores and 8 GiB RAM
  # https://docs.cloud.google.com/compute/docs/general-purpose-machines#c4a_machine_types
  machine_type = local.c4a_machine_type
  # later C4A size changes can stop and restart the same VM
  # https://registry.terraform.io/providers/hashicorp/google/8.11.0/docs/resources/compute_instance#allow_stopping_for_update
  allow_stopping_for_update = true
  deletion_protection       = false
  tags                      = [local.external_agent_vm.name]

  boot_disk {
    source      = google_compute_disk.acme_external_agent_boot.self_link
    auto_delete = false
  }

  network_interface {
    # C4A requires Google's virtual network interface: https://docs.cloud.google.com/compute/docs/general-purpose-machines#c4a_limitations
    nic_type = "GVNIC"
    # Google selects this region's auto-mode subnet; no private CIDR plan is needed
    network = google_compute_network.acme_external_agent.id
    # outbound IPv4 dependencies (such as GitHub) need a public IP without Cloud NAT; VPC firewall denies public ingress
    #trivy:ignore:GCP-0031
    access_config {
      nat_ip = google_compute_address.acme_external_agent_public_ipv4.address
    }
  }

  # this identity authenticates Tailscale enrollment and Vertex AI access via ADC
  service_account {
    email  = google_service_account.acme_external_agent_tailscale.email
    scopes = ["cloud-platform"]
  }

  metadata = {
    # Google's guest agent installs the agent host's separate administrator public key
    # https://docs.cloud.google.com/compute/docs/connect/add-ssh-keys
    ssh-keys               = "${local.admin_username}:${var.external_agent_admin_public_key}"
    block-project-ssh-keys = "true"
    serial-port-enable     = "false"
    user-data              = module.acme_external_agent_tailscale_bootstrap.rendered
  }

  # persistent agent sessions should survive normal operation without Spot eviction
  scheduling {
    provisioning_model  = "STANDARD"
    automatic_restart   = true
    on_host_maintenance = "MIGRATE"
  }
}
