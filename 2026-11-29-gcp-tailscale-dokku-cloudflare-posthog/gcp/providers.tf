# declare provider requirements here; configured providers are passed in by the root module
terraform {
  required_providers {
    cloudinit = {
      source = "hashicorp/cloudinit"
    }
    tailscale = {
      source = "tailscale/tailscale"
    }
    google = {
      source = "hashicorp/google"
    }
  }
}
