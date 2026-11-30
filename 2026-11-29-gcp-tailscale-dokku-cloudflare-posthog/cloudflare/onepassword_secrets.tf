# read Worker signing and analytics secrets through 1Password
#
# - use named sections for custom fields and configure provider authentication in the parent module
# - the Worker version requires stateful binding text, so bindings and 1Password reads persist in encrypted state
#   https://github.com/cloudflare/terraform-provider-cloudflare/issues/7239

locals {
  onepassword_secrets = {
    givebutter_webhook_signing_secret = data.onepassword_item.givebutter.section_map["terraform-secrets"].field_map["webhook-signing-secret"].value
    posthog_secret_key                = data.onepassword_item.posthog.section_map["terraform-secrets"].field_map["public-key"].value
    meta_pixel_key                    = data.onepassword_item.meta_pixel.section_map["terraform-secrets"].field_map["conversion-api-token"].value
  }
}

data "onepassword_item" "givebutter" {
  vault = var.OP_VAULT_UID
  # item "GiveButter Webhook Signing Secret"
  uuid = "givebutteruuid000000000008"
}

data "onepassword_item" "posthog" {
  vault = var.OP_VAULT_UID
  # item "PostHog MyApp"
  uuid = "posthogappuuid000000000009"
}

data "onepassword_item" "meta_pixel" {
  vault = var.OP_VAULT_UID
  # item "Facebook Meta Tracking Pixel"
  uuid = "metapixeluuid0000000000010"
}
