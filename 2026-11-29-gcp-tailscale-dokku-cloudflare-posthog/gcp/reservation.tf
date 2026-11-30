# reserve zonal capacity for matching C4A VMs in this project

resource "google_compute_reservation" "acme_c4a_capacity" {
  name    = "${var.base_name}-c4a-capacity"
  project = var.project_id
  zone    = var.vm.zone

  # existing matching VMs can consume automatic reservations without restarting
  # https://docs.cloud.google.com/compute/docs/instances/reservations-consume
  specific_reservation_required = false

  specific_reservation {
    # hold one slot for each of the two existing VMs
    count = 2

    instance_properties {
      machine_type = local.c4a_machine_type
    }
  }

  depends_on = [google_project_service.acme_compute_api]
}
