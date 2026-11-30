# provision the Hermes login and dashboards on the running agent host over SSH
locals {
  hermes_external_account_script = <<-EOT
    set -eu

    ACCOUNT='${var.hermes_dashboards.external.account}'
    if ! id -u "$ACCOUNT" >/dev/null 2>&1; then
      sudo -n useradd --create-home --user-group --home-dir "/home/$ACCOUNT" \
        --shell /bin/bash --comment "Hermes External" "$ACCOUNT"
    fi

    # write as the account so user-controlled paths cannot redirect root writes
    sudo -n -H -u "$ACCOUNT" sh -eu -c '
      install -d -m 700 "$HOME/.ssh"
      KEY_FILE=$(mktemp "$HOME/.ssh/authorized_keys.XXXXXX")
      trap "rm -f -- \"$KEY_FILE\"" EXIT
      printf "%s" "$1" | base64 -d > "$KEY_FILE"
      mv -fT -- "$KEY_FILE" "$HOME/.ssh/authorized_keys"
    ' sh '${base64encode("${trimspace(var.ssh_public_key)}\n")}'
  EOT
}

ephemeral "local_command" "external_agent_known_hosts" {
  command   = "ssh-keygen"
  arguments = ["-F", var.ssh_host]
  # defer the known_hosts check until the provisioner connects during apply
  allow_non_zero_exit_code = true
}

ephemeral "local_command" "external_agent_known_hosts_json" {
  command   = "jc"
  arguments = ["--known-hosts"]
  stdin     = ephemeral.local_command.external_agent_known_hosts.stdout
}

ephemeral "local_command" "external_agent_ssh_config" {
  command   = "ssh"
  arguments = ["-G", "-o", "RequestTTY=no", "${var.ssh_user}@${var.ssh_host}"]
}

ephemeral "local_command" "external_agent_ssh_config_json" {
  command   = "jc"
  arguments = ["--ssh-conf"]
  stdin     = ephemeral.local_command.external_agent_ssh_config.stdout
}

resource "terraform_data" "acme_external_agent_hermes_account" {
  triggers_replace = {
    instance_id = var.vm_instance_id
    script_sha256 = sha256(join("\n", [
      local.hermes_external_account_script,
      local.hermes_dashboard_auth_script,
      var.hermes_install.script,
    ]))
    dashboard_credentials = {
      for dashboard, item in onepassword_item.acme_hermes_dashboard : dashboard => {
        vault_updated_at = item.updated_at
        salt_id          = random_id.hermes_dashboard_password_salt[dashboard].id
      }
    }
  }

  connection {
    host  = var.ssh_host
    user  = var.ssh_user
    agent = true
    # remote-exec uploads its script with broad permissions; keep credentials under the administrator's private home
    script_path = "/home/${var.ssh_user}/.opentofu-hermes-%RAND%.sh"
    # OpenTofu's SSH client negotiates ECDSA on this VM before checking the pin
    host_key = [
      for entry in jsondecode(ephemeral.local_command.external_agent_known_hosts_json.stdout) :
      "${entry.type} ${entry.key}" if entry.marker == null && entry.type == "ecdsa-sha2-nistp256"
    ][0]
    # select the single public identity file from the operator's 1Password bookmark
    agent_identity = format("%s.pub", trimsuffix(
      pathexpand(one(jsondecode(ephemeral.local_command.external_agent_ssh_config_json.stdout)[0].identityfile)),
      ".pub",
    ))
  }

  provisioner "remote-exec" {
    inline = [local.hermes_external_account_script]
  }

  provisioner "remote-exec" {
    inline = concat(["set -eu"], [
      for dashboard, login in local.hermes_dashboard_logins : <<-EOT
        sudo -n flock '${var.hermes_install.lock_path}' runuser -u '${login.account}' -- sh -eu -c '${local.hermes_dashboard_auth_script}' <<'HERMES_AUTH'
        ${local.hermes_dashboard_auth_payloads[dashboard]}
        HERMES_AUTH
      EOT
    ])
  }

  provisioner "remote-exec" {
    inline = [<<-EOT
      sudo -n bash <<'HERMES_INSTALL'
      ${var.hermes_install.script}
      HERMES_INSTALL
    EOT
    ]
  }
}
