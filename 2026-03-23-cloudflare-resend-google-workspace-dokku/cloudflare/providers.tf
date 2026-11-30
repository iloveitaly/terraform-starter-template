terraform {
  required_providers {
    cloudflare = {
      source = "cloudflare/cloudflare"
      # https://registry.terraform.io/providers/cloudflare/cloudflare/latest/docs/guides/version-5-upgrade
      version = "~> 5.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.1"
    }

    # to sync credentials to 1password
    onepassword = {
      source  = "1password/onepassword"
      version = ">=2.1.2"
    }

    googleworkspace = {
      source  = "SamuZad/googleworkspace"
      version = "~> 0.7.0"
      # Temporary: required to destroy the existing managed group. Remove after
      # the first full Email Routing apply has completed successfully.
    }
  }
}

provider "cloudflare" {
  api_key = var.CLOUDFLARE_API_KEY
  email   = "admin@example.com"
}


provider "onepassword" {
  # without this the OP_ACCOUNT password will be picked up and conflict with the OP_SERVICE_ACCOUNT_TOKEN, which is not what we want
  account = ""
}


variable "CLOUDFLARE_API_KEY" {
  type        = string
  description = "Cloudflare API key"
  sensitive   = true
}

variable "CLOUDFLARE_ACCOUNT_ID" {
  type        = string
  description = "Cloudflare Account ID"
  sensitive   = true
}

variable "domain" {
  type        = string
  description = "Domain name to add"
  default     = "example.com"
}
