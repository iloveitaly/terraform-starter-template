# inherit provider configuration and deployment state from the shared infrastructure root
terraform {
  required_providers {
    tailscale = {
      source = "tailscale/tailscale"
    }
    onepassword = {
      source = "1password/onepassword"
    }
  }
}
