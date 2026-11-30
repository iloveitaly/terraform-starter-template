# declare provider sources; configuration and version constraints belong to the root
terraform {
  required_providers {
    cloudflare = {
      source = "cloudflare/cloudflare"
    }
    onepassword = {
      source = "1password/onepassword"
    }
    random = {
      source = "hashicorp/random"
    }
    terracurl = {
      source = "devops-rob/terracurl"
    }
  }
}
