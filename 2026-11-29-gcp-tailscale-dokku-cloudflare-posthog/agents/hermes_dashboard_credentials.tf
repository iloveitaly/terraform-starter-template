# manage the internal and external Hermes dashboard logins in 1Password
locals {
  hermes_dashboard_logins = {
    internal = merge(var.hermes_dashboards.internal, {
      username         = "admin"
      password_version = 1
    })
    external = merge(var.hermes_dashboards.external, {
      username         = var.hermes_dashboards.external.account
      password_version = 1
    })
  }

  hermes_dashboard_auth_script = <<-EOT
    umask 077
    AUTH_PATH="$HOME/${var.hermes_install.auth_relative_path}"
    mkdir -p "$(dirname "$AUTH_PATH")"
    AUTH_TEMP_PATH=$(mktemp "$AUTH_PATH.XXXXXX")
    trap "rm -f -- \"$AUTH_TEMP_PATH\"" EXIT
    base64 -d > "$AUTH_TEMP_PATH"

    # keep the existing signing secret when the credentials are reapplied
    SIGNING_SECRET=""
    if [ -f "$AUTH_PATH" ]; then
      SIGNING_SECRET=$(sed -n "s/^HERMES_DASHBOARD_BASIC_AUTH_SECRET=//p" "$AUTH_PATH")
    fi
    if [ -z "$SIGNING_SECRET" ]; then
      SIGNING_SECRET=$(openssl rand -hex 32)
    fi
    printf "HERMES_DASHBOARD_BASIC_AUTH_SECRET=%s\n" "$SIGNING_SECRET" >> "$AUTH_TEMP_PATH"
    mv -fT -- "$AUTH_TEMP_PATH" "$AUTH_PATH"
  EOT

  hermes_dashboard_auth_payloads = {
    for dashboard, login in local.hermes_dashboard_logins : dashboard => base64encode(join("\n", [
      "HERMES_DASHBOARD_BASIC_AUTH_USERNAME=${login.username}",
      "HERMES_DASHBOARD_BASIC_AUTH_PASSWORD_HASH=${sensitive(trimspace(ephemeral.local_command.hermes_dashboard_password_hash[dashboard].stdout))}",
      "",
    ]))
  }
}

ephemeral "random_password" "acme_hermes_dashboard" {
  for_each = local.hermes_dashboard_logins

  # use alphanumeric passwords so copying them into shell workflows requires no custom escaping
  length  = 64
  special = false
}

resource "onepassword_item" "acme_hermes_dashboard" {
  for_each = local.hermes_dashboard_logins

  vault    = var.OP_VAULT_UID
  title    = "Acme Corp Hermes ${title(each.key)} Dashboard"
  category = "login"
  tags     = var.onepassword_managed_tags
  username = each.value.username
  url      = "https://${var.ssh_host}${each.value.prefix}"

  password_wo         = ephemeral.random_password.acme_hermes_dashboard[each.key].result
  password_wo_version = each.value.password_version
}

resource "random_id" "hermes_dashboard_password_salt" {
  for_each = local.hermes_dashboard_logins

  byte_length = 16
  # Hermes binds sessions to the password hash, so reuse the salt until the vault credential rotates
  keepers = {
    item_uuid        = onepassword_item.acme_hermes_dashboard[each.key].uuid
    password_version = each.value.password_version
  }
}

# read the password back from the created item without retaining it in state
ephemeral "onepassword_item" "acme_hermes_dashboard" {
  for_each = local.hermes_dashboard_logins

  vault = var.OP_VAULT_UID
  uuid  = onepassword_item.acme_hermes_dashboard[each.key].uuid
}

ephemeral "local_command" "hermes_dashboard_password_hash" {
  for_each = local.hermes_dashboard_logins

  command   = "uv"
  arguments = ["run", "--no-project", "python", abspath("${path.module}/hash_dashboard_password.py")]
  stdin = jsonencode({
    password = ephemeral.onepassword_item.acme_hermes_dashboard[each.key].password
    salt     = random_id.hermes_dashboard_password_salt[each.key].b64_std
  })
}
