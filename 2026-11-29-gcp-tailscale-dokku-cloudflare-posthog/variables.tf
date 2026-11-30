# declare deployment inputs for the shared infrastructure root
#
# DNS changes require permission on the specific Cloudflare zone, such as example.com

# account that owns the terraform-state R2 bucket; the backend interpolates this into the S3 endpoint
# reuse this public ID for resources so a stateful 1Password item read cannot copy its API token into state
# sourced from ENV
variable "CLOUDFLARE_ACCOUNT_ID" {
  type        = string
  description = "public Cloudflare account ID for company resources and the R2 state backend"
}

# sourced from ENV
variable "OP_VAULT_UID" {
  type        = string
  description = "UID of the 1Password vault used for ephemeral secret reads and managed items"
  sensitive   = true
}

# sourced from ENV
variable "STATE_ENCRYPTION_PASSPHRASE" {
  type        = string
  description = "1Password passphrase used to encrypt deployment state and saved plans"
  sensitive   = true
  nullable    = false
}

# sourced from ENV
variable "ADMIN_PUBLIC_KEY" {
  description = "OpenSSH public key read from 1Password by the guarded Justfile for application VM administration"
  type        = string
  nullable    = false
}

# sourced from ENV
variable "EXTERNAL_AGENT_ADMIN_PUBLIC_KEY" {
  description = "OpenSSH public key read from the external agent's separate 1Password SSH Key item by the guarded Justfile"
  type        = string
  nullable    = false
}

variable "acme_app_public_uploads_domain" {
  description = "public R2 custom domain serving Acme Corp application uploads"
  type        = string
  default     = "uploads.example.com"
}
