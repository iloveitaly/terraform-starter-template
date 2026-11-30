# read the Vector log ingestion tokens
locals {
  onepassword_secrets = {
    posthog_token = data.onepassword_item.vector_posthog.section_map["terraform-secrets"].field_map["public-key"].value
    # the item's default section has an empty label in the provider's section map
    betterstack_token = data.onepassword_item.vector_betterstack.section_map[""].field_map["logging-token"].value
  }
}

data "onepassword_item" "vector_posthog" {
  vault = var.OP_VAULT_UID
  # item "PostHog MyApp"
  uuid = "posthogappuuid000000000009"
}

data "onepassword_item" "vector_betterstack" {
  vault = var.OP_VAULT_UID
  # item "BetterStack MyApp Logging"
  uuid = "betterstackuuid00000000011"
}
