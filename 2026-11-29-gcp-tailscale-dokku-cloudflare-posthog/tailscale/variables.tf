# declare company role tags, deployment identities, and vault settings
variable "tags" {
  description = "shared server, application, external agent, CI, and Terraform tags used throughout company infrastructure"
  type = object({
    server         = string
    application    = string
    external_agent = string
    ci             = string
    terraform      = string
  })
}


variable "github_deployments" {
  description = "repositories and exact Git refs allowed to enroll deployment runners"
  type = map(object({
    repository = string
    ref        = string
  }))
}

variable "OP_VAULT_UID" {
  description = "1Password vault UID used for connection details and generated configuration"
  type        = string
  sensitive   = true
}

variable "onepassword_managed_tags" {
  description = "tags applied to Terraform-managed 1Password items"
  type        = list(string)
}
