# hand off the application host to Dokku and publish connection details for manual SSH bookmarks

# keep the provider's SSH connection behind the installer in the apply graph
output "acme_app_host" {
  description = "Tailscale hostname of the application VM for the Dokku provider"
  value       = module.acme_app_dokku_install.ssh_host
}

output "acme_app_instance_id" {
  description = "Instance identity used to rerun host setup after VM replacement"
  value       = google_compute_instance.acme_app.instance_id
}

output "external_agent_instance_id" {
  description = "Instance identity used to rerun Hermes provisioning after VM replacement"
  value       = google_compute_instance.acme_external_agent.instance_id

  # wait for first-boot enrollment before the SSH provisioner connects
  depends_on = [data.tailscale_device.acme_vms["acme_external_agent"]]
}

# cloud-init creates these Tailscale devices outside Terraform, so discover their assigned addresses
# https://registry.terraform.io/providers/tailscale/tailscale/0.30.0/docs/data-sources/device
data "tailscale_device" "acme_vms" {
  for_each = local.vm_connection_hosts

  hostname = each.value.hostname
  # allow ten minutes for first-boot package installation and enrollment after the VM API returns
  wait_for = "10m"

  # Tailscale hostnames are known during planning; wait for the VMs to be created before looking them up
  depends_on = [google_compute_instance.acme_app, google_compute_instance.acme_external_agent]
}

output "vm_connections" {
  description = "Public IPv4, Tailscale IPv4/full DNS name, SSH username, and 1Password SSH bookmark URL for each company VM"
  value = {
    for workload, device in data.tailscale_device.acme_vms : workload => {
      public_ip = local.vm_connection_hosts[workload].public_ip
      # Tailscale returns both address families; select IPv4 without relying on API ordering
      tailscale_ip       = one([for address in device.addresses : address if !strcontains(address, ":")])
      tailscale_dns_name = device.name
      username           = local.admin_username
      # the provider may report a null name during planning until the device lookup runs
      "1p_connection_string" = device.name == null ? null : "ssh://${local.admin_username}@${device.name}"
    }
  }
}

output "admin_username" {
  description = "Linux administrator username for the application VM"
  value       = local.admin_username
}
