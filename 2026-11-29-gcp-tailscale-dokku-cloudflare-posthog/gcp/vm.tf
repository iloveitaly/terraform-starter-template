# provision the application VM and its retained data disk
#
# - the company project uses Google Cloud credits and Iowa's lower regional pricing
# - use an on-demand instance with two ARM cores, 8 GiB RAM, and 125 GiB of storage while sizing is being established

resource "google_compute_disk" "acme_app_boot" {
  name   = "${var.vm.name}-boot"
  labels = local.labels
  zone   = var.vm.zone
  # the C4A family uses Hyperdisk rather than the Persistent Disk types supported by older VM families
  # Hyperdisk Balanced is a durable, network-attached SSD accessed through an NVMe interface
  type = "hyperdisk-balanced"
  size = 125
  # these baseline performance allocations are included in Hyperdisk Balanced capacity pricing
  # IOPS measures disk operations per second; throughput measures data transferred in MiB per second
  provisioned_iops       = local.boot_disk_baseline.iops
  provisioned_throughput = local.boot_disk_baseline.throughput
  # the Axion processors require an ARM64 operating system and ARM64 application images
  # image families: https://docs.cloud.google.com/compute/docs/images/os-details#ubuntu
  image      = local.ubuntu_arm64_image
  depends_on = [google_project_service.acme_compute_api]
  # the PostgreSQL and Dokku data live on this disk, so replacement must be deliberate
  lifecycle {
    # changing zones replaces a disk; protect the boot volume now that the VM is reachable
    # https://opentofu.org/docs/language/meta-arguments/lifecycle/
    prevent_destroy = true
  }
}

resource "google_compute_instance" "acme_app" {
  # a Compute Engine instance is a virtual Linux server, equivalent to a VPS
  name   = var.vm.name
  labels = local.labels
  # us-central1 is the Iowa region; -b selects an availability zone within that region
  zone = var.vm.zone
  # c4a-standard-2 provides two physical ARM CPU cores and 8 GiB of RAM
  machine_type = local.c4a_machine_type
  # the API deletion guard also protects against deletion outside Terraform
  deletion_protection = true
  tags                = [local.network_tag]

  # retain the data disk even when an operator explicitly removes the VM
  boot_disk {
    source      = google_compute_disk.acme_app_boot.self_link
    auto_delete = false
  }

  network_interface {
    # C4A requires Google's virtual network card (gVNIC) rather than the older VirtIO interface
    nic_type = "GVNIC"
    # auto-mode selects the subnet for this VM's region: https://registry.terraform.io/providers/hashicorp/google/8.11.0/docs/resources/compute_instance
    network = google_compute_network.acme_app.id
    # the reserved IPv4 serves outbound dependencies and the allowlisted Retool SSH tunnel
    #trivy:ignore:GCP-0031
    access_config {
      nat_ip = google_compute_address.acme_app_public_ipv4.address
    }
  }

  # OAuth scopes limit Google API access; IAM grants no resource permissions to this identity
  service_account {
    email  = google_service_account.acme_app_tailscale.email
    scopes = ["cloud-platform"]
  }

  metadata = {
    # Google's guest agent authorizes this admin key without a custom script: https://docs.cloud.google.com/compute/docs/connect/add-ssh-keys
    ssh-keys = "${local.admin_username}:${var.admin_public_key}"
    # only instance-specific keys grant access to this host
    block-project-ssh-keys = "true"
    # enable console access on demand; a local console password must be prepared separately
    serial-port-enable = "false"
    # cloud-init installs services and enrolls Tailscale using Google's instance identity
    user-data = module.acme_app_tailscale_bootstrap.rendered
  }

  # the single host carries the database and queue, so it must not be interruptible Spot capacity
  scheduling {
    provisioning_model  = "STANDARD"
    automatic_restart   = true
    on_host_maintenance = "MIGRATE"
  }
}
