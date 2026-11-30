# publish generated service URLs to the application's deployment vault
#
# store one field per service in a single item so op:// references vary only by field name

resource "onepassword_item" "acme_app_service_hosts" {
  vault    = var.OP_VAULT_UID
  title    = "terraform-generated-hosts"
  category = "login"
  tags     = var.onepassword_managed_tags

  section {
    label = "hosts"

    # a list, not a map: the provider matches fields by position, so this order must stay identical
    # to the field order in the 1password item or every field shows up as relabeled. Append new
    # entries at the end
    dynamic "field" {
      # this is a key line which generates a field in 1p for each service
      for_each = [
        {
          field = "geoip-base-url"
          # TODO we should not couple implementation details like this
          # app/utils/geoip.py asserts a trailing slash
          value = "${local.origins.geoip}/"
        },
        {
          field = "posthog-proxy-origin"
          value = local.origins.posthog
        },
        {
          field = "sentry-proxy-origin"
          value = local.origins.sentry
        },
        {
          field = "zips-api-base"
          value = local.origins.zips
        },
        {
          field = "download-base-url"
          value = local.origins.downloads
        },
      ]

      content {
        label = field.value.field
        type  = "URL"
        value = field.value.value
      }
    }
  }
}
