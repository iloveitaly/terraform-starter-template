# enable Google APIs for VM provisioning, recovery access, and Vertex AI
#
# these APIs are project-wide and must survive removal of this module

resource "google_project_service" "acme_compute_api" {
  service            = "compute.googleapis.com"
  disable_on_destroy = false
}

resource "google_project_service" "acme_iap_api" {
  service            = "iap.googleapis.com"
  disable_on_destroy = false
}

resource "google_project_service" "acme_iam_api" {
  service            = "iam.googleapis.com"
  disable_on_destroy = false
}

resource "google_project_service" "acme_vertex_ai_api" {
  service            = "aiplatform.googleapis.com"
  disable_on_destroy = false
}
