# declare VM deployment inputs and inherited company settings
variable "base_name" {
  description = "shared company name prefix used for Google network tags and VM identity naming"
  type        = string
}

variable "vm" {
  description = "Google VM name and location plus the application host's full Tailscale DNS name"
  type = object({
    name           = string
    tailscale_fqdn = string
    region         = string
    zone           = string
  })
}

variable "environment" {
  description = "deployment environment included in Google resource labels"
  type        = string
}

variable "project_id" {
  description = "Google Cloud project that owns the company VM and its network resources"
  type        = string
}

variable "tailscale_server_tags" {
  description = "Tailscale tags assigned to the persistent VM during federated enrollment"
  type        = set(string)
}

variable "external_agent_tailscale_tags" {
  description = "Shared server tag and agent-specific tag used by the external agent's federated enrollment"
  type        = set(string)
}

variable "admin_public_key" {
  description = "OpenSSH public key granting administrator access to the application VM"
  type        = string
}

variable "external_agent_admin_public_key" {
  description = "OpenSSH public key granting administrator access to the external agent VM independently of the application key"
  type        = string
}

variable "admin_email" {
  description = "Google account email granted IAP recovery tunnel access"
  type        = string
}

variable "retool_ssh_source_ranges" {
  description = "Retool Cloud outbound IPv4 CIDRs allowed to reach SSH on the application VM"
  type        = list(string)
}

variable "external_agent_bootstrap" {
  description = "Tailscale hostname and secret-free Hermes setup for first boot on the agents VM"
  type = object({
    tailscale_hostname       = string
    hermes_internal_username = string
    hermes_external_username = string
    hermes_install_script    = string
  })
}
