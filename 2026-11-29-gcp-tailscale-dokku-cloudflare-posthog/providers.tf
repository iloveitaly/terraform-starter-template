# configure root providers and pin versions shared by all child modules
locals {
  cloudflare_dns_api_token = ephemeral.onepassword_item.acme_cloudflare.section_map["terraform-secrets"].field_map["dns-api-token"].value
}

terraform {
  required_providers {
    local = {
      source  = "hashicorp/local"
      version = "~> 2.9.0"
    }
    cloudinit = {
      source  = "hashicorp/cloudinit"
      version = "~> 2.4.1"
    }
    tailscale = {
      source  = "tailscale/tailscale"
      version = "~> 0.30.0"
    }
    google = {
      source  = "hashicorp/google"
      version = "~> 8.11.0"
    }
    cloudflare = {
      source = "cloudflare/cloudflare"
      # https://registry.terraform.io/providers/cloudflare/cloudflare/latest/docs/guides/version-5-upgrade
      version = "~> 5.29.0"
    }
    terracurl = {
      source  = "devops-rob/terracurl"
      version = "~> 2.11.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.9.0"
    }

    # the Dokku module configures the SSH connection for this provider
    system = {
      source  = "neuspaces/system"
      version = "~> 0.5.0"
    }
    docker = {
      source  = "registry.opentofu.org/kreuzwerker/docker"
      version = "~> 4.6.0"
    }
    dokku = {
      # the local provider override supplies app networking, image deployment, and backups
      source  = "aaronstillwell/dokku"
      version = "~> 0.5.3"
    }

    # to sync credentials to 1password
    onepassword = {
      source  = "1password/onepassword"
      version = "~> 3.4.1"
    }
    posthog = {
      source  = "posthog/posthog"
      version = "~> 1.0.32"
    }
  }
}

# company API credentials are read ephemerally, independently of this Mac's Tailscale login
provider "tailscale" {
  oauth_client_id     = ephemeral.onepassword_item.acme_tailscale.section_map["oauth"].field_map["client-id"].value
  oauth_client_secret = ephemeral.onepassword_item.acme_tailscale.section_map["oauth"].field_map["client-secret"].value

  # company identity supplied by the Tailscale Admin's handoff; this is not a credential
  tailnet = "T00000000011CNTRL"
}

provider "cloudflare" {
  api_token = local.cloudflare_dns_api_token
}

# use the same zone credential for the DMARC endpoint missing from the Cloudflare provider
provider "terracurl" {
  alias = "cloudflare"

  default_headers = {
    Authorization = "Bearer ${local.cloudflare_dns_api_token}"
  }
}

provider "posthog" {
  api_key = ephemeral.onepassword_item.myapp_posthog.section_map["keys"].field_map["terraform"].value

  # myapp production project on posthog us cloud
  # https://us.posthog.com/project/123456/
  host       = "https://us.posthog.com"
  project_id = "123456"
}

provider "onepassword" {
  # without this the OP_ACCOUNT password will be picked up and conflict with the OP_SERVICE_ACCOUNT_TOKEN, which is not what we want
  account = ""
}

# use local Google user ADC without creating or distributing a service-account key
# https://docs.cloud.google.com/docs/terraform/authentication
provider "google" {
  # keep the provider instance address referenced by existing GCP state
  alias    = "vm"
  for_each = { main = true }

  project = local.gcp_project_id
  region  = local.acme_vm.region
  zone    = local.acme_vm.zone
}
