# provision Retool's unprivileged PostgreSQL tunnel account on the application VM
locals {
  # standard PostgreSQL port, reachable from sshd on the VM's loopback interface
  retool_postgres_address = "127.0.0.1:5432"
  retool_authorized_keys  = "/etc/ssh/retool_authorized_keys"
  retool_ssh_source_list  = join(",", var.retool_ssh_source_ranges)
}

resource "system_user" "acme_retool" {
  # Retool Cloud always connects with this username
  name   = "retool"
  group  = "nogroup"
  system = true
  shell  = "/usr/sbin/nologin"
}

resource "system_file" "acme_retool_sshd" {
  path  = "/etc/ssh/sshd_config.d/40-retool.conf"
  user  = "root"
  group = "root"
  mode  = "644"

  content = <<-EOT
    Match Address ${local.retool_ssh_source_list} User *,!${system_user.acme_retool.name}
        DenyUsers *

    Match User ${system_user.acme_retool.name}
        AuthenticationMethods publickey
        AuthorizedKeysFile ${local.retool_authorized_keys}
        AuthorizedKeysCommand none
        # Retool documents legacy RSA signature support for its Cloud SSH client
        # https://docs.retool.com/data-sources/guides/connections/ssh-tunnels#ssh-tunneling-with-openssh-87-and-newer
        PubkeyAcceptedAlgorithms +ssh-rsa
        AllowTcpForwarding local
        PermitOpen ${local.retool_postgres_address}
        AllowStreamLocalForwarding no
        AllowAgentForwarding no
        X11Forwarding no
        PermitTunnel no
        MaxSessions 0
  EOT
}

resource "terraform_data" "acme_retool_sshd_reload" {
  triggers_replace = var.vm_instance_id

  lifecycle {
    replace_triggered_by = [system_file.acme_retool_sshd]
  }

  connection {
    host           = var.ssh_host
    user           = var.docker_ssh_user
    host_key       = var.vm_ssh_host_key
    agent          = true
    agent_identity = var.vm_ssh_identity_file
  }

  provisioner "remote-exec" {
    # Ubuntu's ssh.service validates the configuration before signaling sshd
    inline = ["sudo -n systemctl reload ssh.service"]
  }

  depends_on = [system_file.acme_retool_sshd]
}

resource "system_file" "acme_retool_authorized_keys" {
  path  = local.retool_authorized_keys
  user  = "root"
  group = "root"
  # sshd reads this root-owned file as the authenticating user
  mode    = "644"
  content = "from=\"${local.retool_ssh_source_list}\",restrict,port-forwarding ${var.retool_ssh_public_key}\n"

  depends_on = [terraform_data.acme_retool_sshd_reload]
}
