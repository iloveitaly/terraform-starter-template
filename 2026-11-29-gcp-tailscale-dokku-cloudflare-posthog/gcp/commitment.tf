# purchase a regional resource-based discount for the two always-on C4A VMs

resource "google_compute_region_commitment" "acme_c4a_commitment" {
  name    = "${var.base_name}-c4a-one-year"
  project = var.project_id
  region  = var.vm.region
  # use the one-year C4A hardware contract and let it expire at the end of its term
  # https://docs.cloud.google.com/compute/docs/committed-use-discounts/purchase-commitments
  category   = "MACHINE"
  type       = "GENERAL_PURPOSE_C4A"
  plan       = "TWELVE_MONTH"
  auto_renew = false

  # cover two c4a-standard-2 VMs with two vCPUs and 8 GiB each
  resources {
    type   = "VCPU"
    amount = "4"
  }

  resources {
    type   = "MEMORY"
    amount = "16384"
  }

  lifecycle {
    # removing the resource from state would leave the uncancelable contract active
    prevent_destroy = true
  }

  depends_on = [google_project_service.acme_compute_api]
}
