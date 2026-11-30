# grant Hermes read access to monitor Cloudflare Workers, Tunnels, Stream analytics, and domain security

locals {
  # DMARC aggregates use GraphQL, while configuration checks use DMARC Management and DNS
  # https://developers.cloudflare.com/fundamentals/api/reference/permissions/#zone-permissions
  hermes_zone_permission_names = toset([
    "Analytics Read",
    "DNS Read",
    "Email Security DMARC Reports Read",
    "SSL and Certificates Read",
    "Zone Read",
    "Zone Security Center Insights Read",
    "Zone Settings Read",
  ])

  hermes_zone_permission_ids = {
    for name in local.hermes_zone_permission_names : name => distinct([
      for group in data.cloudflare_account_api_token_permission_groups_list.hermes_zone_monitoring.result : group.id
      # the token reference omits the Read suffix used by the API reference
      if name == (group.name == "Zone Security Center Insights" ? "${group.name} Read" : group.name)
    ])
  }
  hermes_unresolved_zone_permissions = [
    for name, ids in local.hermes_zone_permission_ids : name if length(ids) != 1
  ]
}

ephemeral "onepassword_item" "hermes_workers_monitoring_bootstrap" {
  vault = var.OP_VAULT_UID
  # cloudflare internal agents api token holds the secret that cloudflare omits on import
  # item "Cloudflare Internal Agents API Token"
  uuid = "cfmonitoruuid0000000000012"
}

data "cloudflare_account_api_token_permission_groups_list" "hermes_account_monitoring" {
  for_each = toset([
    # Stream viewing minutes are queried through account-level GraphQL analytics
    # https://developers.cloudflare.com/stream/getting-analytics/fetching-bulk-analytics/
    "Account Analytics Read",
    # https://developers.cloudflare.com/api/resources/zero_trust/subresources/tunnels/subresources/cloudflared/methods/list/
    "Cloudflare Tunnel Read",
    # the Workers Issues API accepts this account-level read permission
    # https://developers.cloudflare.com/api/resources/workers/subresources/observability/subresources/issues/methods/list/
    "Workers Observability Read",
  ])

  account_id = var.CLOUDFLARE_ACCOUNT_ID
  name       = each.key
  scope      = "com.cloudflare.api.account"
}

data "cloudflare_account_api_token_permission_groups_list" "hermes_zone_monitoring" {
  account_id = var.CLOUDFLARE_ACCOUNT_ID
  scope      = "com.cloudflare.api.account.zone"
}

resource "cloudflare_account_token" "acme_hermes_worker_monitoring" {
  account_id = var.CLOUDFLARE_ACCOUNT_ID
  name       = "Cloudflare Tokens for Hermes Monitoring"

  policies = [
    {
      effect = "allow"
      permission_groups = [
        for group in data.cloudflare_account_api_token_permission_groups_list.hermes_account_monitoring : {
          id = one(group.result).id
        }
      ]
      # restrict the permission to the deployment account
      # https://developers.cloudflare.com/fundamentals/api/how-to/create-via-api/#account
      resources = jsonencode({
        "com.cloudflare.api.account.${var.CLOUDFLARE_ACCOUNT_ID}" = "*"
      })
    },
    {
      effect = "allow"
      permission_groups = [
        for ids in local.hermes_zone_permission_ids : {
          id = one(ids)
        }
      ]
      resources = jsonencode({
        for zone in data.cloudflare_zones.dmarc.result : "com.cloudflare.api.account.zone.${zone.id}" => "*"
      })
    },
  ]

  lifecycle {
    precondition {
      condition     = length(local.hermes_unresolved_zone_permissions) == 0
      error_message = "Expected one Cloudflare zone permission group for each of: ${join(", ", local.hermes_unresolved_zone_permissions)}."
    }
  }
}

resource "onepassword_item" "acme_hermes_worker_monitoring" {
  vault      = var.OP_VAULT_UID
  title      = cloudflare_account_token.acme_hermes_worker_monitoring.name
  category   = "password"
  tags       = var.onepassword_managed_tags
  note_value = "For monitoring Cloudflare Workers, Tunnels, Stream analytics, and domain security on Hermes."

  # an imported token has no value in cloudflare state
  password_wo = coalesce(
    cloudflare_account_token.acme_hermes_worker_monitoring.value,
    ephemeral.onepassword_item.hermes_workers_monitoring_bootstrap.credential,
  )
  # 1password only writes a new password when the version increases
  password_wo_version = tonumber(formatdate("YYYYMMDDhhmmss", cloudflare_account_token.acme_hermes_worker_monitoring.issued_on))

  section {
    label = "cloudflare"

    field {
      label = "account-id"
      type  = "STRING"
      value = cloudflare_account_token.acme_hermes_worker_monitoring.account_id
    }
  }
}
