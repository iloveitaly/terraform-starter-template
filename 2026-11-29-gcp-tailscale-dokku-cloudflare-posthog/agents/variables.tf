# declare the enrolled host and shared Hermes bootstrap inputs
variable "ssh_host" {
  description = "Configured MagicDNS hostname of the agents VM, known during planning"
  type        = string
}

variable "ssh_user" {
  description = "Administrator account used to provision the agents VM"
  type        = string
}

variable "ssh_public_key" {
  description = "Administrator SSH public key also authorized for the external Hermes account"
  type        = string
}

variable "vm_instance_id" {
  description = "Agents VM instance ID from the GCP output that waits for Tailscale enrollment"
  type        = string
}

variable "hermes_install" {
  description = "Shared first-boot and SSH installer plus its lock and credential file locations"
  type = object({
    script             = string
    lock_path          = string
    auth_relative_path = string
  })
}

variable "hermes_dashboards" {
  description = "Unix accounts and Tailscale Serve prefixes shared with first-boot provisioning"
  type = map(object({
    account = string
    prefix  = string
  }))
}

# sourced from ENV
variable "OP_VAULT_UID" {
  description = "1Password vault UUID for the managed Hermes dashboard logins"
  type        = string
}

variable "onepassword_managed_tags" {
  description = "Tags for Terraform-managed 1Password items"
  type        = list(string)
}
