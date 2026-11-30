# provision the company VPC and reserved outbound IPv4 address
#
# a dedicated virtual private cloud keeps the VM outside the default network's permissive SSH rules

resource "google_compute_network" "acme_app" {
  name = var.vm.name
  # let Google choose regional subnets and IP ranges instead of maintaining an address plan: https://docs.cloud.google.com/vpc/docs/vpc#subnet-ranges
  auto_create_subnetworks = true
  depends_on              = [google_project_service.acme_compute_api]
}

# outbound connections use this reserved address; public application ingress uses the tunnel
resource "google_compute_address" "acme_app_public_ipv4" {
  labels       = local.labels
  address_type = "EXTERNAL"
  ip_version   = "IPV4"
  name         = var.vm.name
  region       = var.vm.region
  depends_on   = [google_project_service.acme_compute_api]
}
