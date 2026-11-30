# root provider authentication read ephemerally through the 1Password provider
#
# - custom fields require a named section; the provider has no root field_map
# - R2 deployment state backend credentials stay in the guarded Justfile, outside Terraform
# - Worker secrets are read inside the Cloudflare child module to avoid returning secrets as outputs
# - admin SSH public keys are field-scoped in the Justfile so private keys never enter Terraform

# keep this item ephemeral; an ordinary data source would persist every field, including the API token
ephemeral "onepassword_item" "acme_cloudflare" {
  vault = var.OP_VAULT_UID
  # item "Acme Corp CloudFlare"
  uuid = "cfitemuuid0000000000000001"
}

# provider configuration accepts ephemeral credentials without retaining the item in plans or state
ephemeral "onepassword_item" "acme_tailscale" {
  vault = var.OP_VAULT_UID
  # item "Acme Corp Tailscale Terraform"
  uuid = "tailscaleuuid0000000000006"
}

ephemeral "onepassword_item" "myapp_posthog" {
  vault = var.OP_VAULT_UID
  # item "Posthog Keys"
  uuid = "posthogkeysuuid00000000007"
}
