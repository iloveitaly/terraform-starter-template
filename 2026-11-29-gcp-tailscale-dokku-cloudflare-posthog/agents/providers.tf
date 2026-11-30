# consume the shared root providers for SSH discovery and dashboard credentials
terraform {
  required_providers {
    local = {
      source = "hashicorp/local"
    }
    onepassword = {
      source = "1password/onepassword"
    }
    random = {
      source = "hashicorp/random"
    }
  }
}
