# declare application settings inherited from the infrastructure root
variable "OP_VAULT_UID" {
  description = "UUID of the 1Password vault for Vector logging and PostgreSQL credentials"
  type        = string
}

variable "onepassword_managed_tags" {
  description = "Tags applied to Terraform-managed 1Password items"
  type        = list(string)
}

variable "database_backup_destination" {
  description = "R2 bucket with its backup path and account-level S3 endpoint"
  type = object({
    bucket       = string
    endpoint_url = string
  })
}

variable "database_backup_credentials" {
  description = "S3 credentials and rotation version derived from the R2 backup bucket's account token"
  type = object({
    access_key_id     = string
    secret_access_key = string
    version           = number
  })
  sensitive = true
}

variable "postgres_backup_heartbeat_url" {
  description = "Uptime Kuma push URL sent to Dokku after provisioning the PostgreSQL backup schedule"
  type        = string
  sensitive   = true
  ephemeral   = true
}

variable "ssh_host" {
  description = "Tailscale hostname of the application VM passed in by the GCP module"
  type        = string
}

variable "retool_ssh_public_key" {
  description = "Public key downloaded from the Retool organization for the database tunnel"
  type        = string
}

variable "retool_ssh_source_ranges" {
  description = "Retool Cloud outbound IPv4 CIDRs authorized to use the tunnel key"
  type        = list(string)
}

variable "production_app_hostname" {
  description = "Production application hostname served by the Dokku app"
  type        = string
}

variable "lookup_service_ports" {
  description = "Container and host ports for the GeoIP and ZIP code services"
  type = object({
    geoip    = number
    zipcodes = number
  })
}

variable "base_name" {
  description = "Prefix for VM container names and the application Docker network"
  type        = string
}

variable "docker_ssh_user" {
  description = "Administrator SSH user granted access to the Docker daemon during apply"
  type        = string
}

variable "cloudflared_tunnel_token" {
  description = "Cloudflare credential installed as the connector's host token file"
  type        = string
  sensitive   = true

  validation {
    condition     = length(trimspace(var.cloudflared_tunnel_token)) > 0
    error_message = "The Cloudflare tunnel token must not be empty."
  }
}

variable "vm_ssh_identity_file" {
  description = "Path to the local public key used to select the VM administrator identity from the SSH agent"
  type        = string
  ephemeral   = true
}

variable "vm_ssh_host_key" {
  description = "Verified SSH public host key for the application VM"
  type        = string
  ephemeral   = true

  validation {
    condition     = trimspace(var.vm_ssh_host_key) != ""
    error_message = "Record the verified app VM ECDSA host key in ~/.ssh/known_hosts."
  }
}

variable "vm_instance_id" {
  description = "Instance identity of the application VM"
  type        = string
}
