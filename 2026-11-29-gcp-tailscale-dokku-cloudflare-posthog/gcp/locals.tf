# host administration, network tags, labels, and recovery settings for the GCP VM
locals {
  admin_username = "deploy"
  # Google network tags select firewall targets; Tailscale access tags are separate inputs
  network_tag = var.base_name

  labels = {
    application = local.network_tag
    environment = var.environment
  }

  # keep the agent's location independent so moving the application host does not replace this disk
  # Google resource names and MagicDNS hostnames use hyphens; Terraform labels retain acme_external_agent
  external_agent_vm = {
    name               = "${var.base_name}-external-agent"
    tailscale_hostname = var.external_agent_bootstrap.tailscale_hostname
    # Iowa retains the low US pricing used for company infrastructure
    region = "us-central1"
    # use the same Iowa zone as the app, where the C4A series is offered
    # https://docs.cloud.google.com/compute/docs/regions-zones
    zone = "us-central1-b"
  }
  external_agent_labels = merge(local.labels, {
    application = local.external_agent_vm.name
  })

  # both hosts use two ARM cores and 8 GiB RAM; reservations must match the VM shape
  # https://docs.cloud.google.com/compute/docs/general-purpose-machines#c4a_machine_types
  c4a_machine_type = "c4a-standard-2"

  # enrollment and the device lookup use the first label of the full MagicDNS name
  acme_app_tailscale_hostname = split(".", var.vm.tailscale_fqdn)[0]

  # one workload map drives device discovery and connection outputs so host/IP pairs stay aligned
  vm_connection_hosts = {
    acme_app = {
      hostname  = local.acme_app_tailscale_hostname
      public_ip = google_compute_address.acme_app_public_ipv4.address
    }
    acme_external_agent = {
      hostname  = local.external_agent_vm.tailscale_hostname
      public_ip = google_compute_address.acme_external_agent_public_ipv4.address
    }
  }

  # Google's IAP TCP-forwarding range: https://docs.cloud.google.com/iap/docs/using-tcp-forwarding#create-firewall-rule
  iap_tcp_forwarding_cidr = "35.235.240.0/20"

  # Axion requires an ARM64 guest image
  # https://docs.cloud.google.com/compute/docs/images/os-details#ubuntu
  ubuntu_arm64_image = "ubuntu-os-cloud/ubuntu-2604-lts-arm64"

  # included Hyperdisk Balanced baseline avoids additional performance charges
  # https://docs.cloud.google.com/compute/docs/disks/hd-types/hyperdisk-balanced#baseline_performance
  boot_disk_baseline = {
    iops       = 3000
    throughput = 140
  }
}
