# accept shared company settings and deployment inputs from the infrastructure root
variable "base_name" {
  description = "company resource name prefix shared with the VM and application modules"
  type        = string
}

variable "company_domain" {
  description = "existing company Cloudflare DNS zone hosting service subdomains"
  type        = string
}

variable "production_app_hostname" {
  description = "Production application hostname served by the tunnel"
  type        = string
}

variable "acme_app_public_uploads_domain" {
  description = "public R2 custom domain serving Acme Corp application uploads"
  type        = string
}

variable "lookup_service_ports" {
  description = "Ports of the GeoIP and ZIP code services on the tunnel connector's host"
  type = object({
    geoip    = number
    zipcodes = number
  })
}

variable "CLOUDFLARE_ACCOUNT_ID" {
  description = "public Cloudflare account ID supplied by the root's Justfile bootstrap input"
  type        = string
}

variable "OP_VAULT_UID" {
  description = "1Password vault UID for Worker secrets and generated service credentials"
  type        = string
  sensitive   = true
}

variable "onepassword_managed_tags" {
  description = "company ownership and environment tags applied to generated 1Password items"
  type        = list(string)
}

