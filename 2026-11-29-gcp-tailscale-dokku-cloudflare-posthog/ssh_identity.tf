# discover the app VM client identity and trusted server key from local OpenSSH files
ephemeral "local_command" "app_vm_ssh_config" {
  command = "ssh"
  # suppress the TTY warning when the local provider runs SSH without a terminal
  arguments = [
    "-G", "-o", "RequestTTY=no",
    "${module.gcp.admin_username}@${local.acme_vm.tailscale_fqdn}",
  ]
}

ephemeral "local_command" "app_vm_ssh_config_json" {
  command   = "jc"
  arguments = ["--ssh-conf"]
  stdin     = ephemeral.local_command.app_vm_ssh_config.stdout
}

# the known_hosts key verifies the VM before the agent's client key authenticates the operator
ephemeral "local_command" "app_vm_known_hosts" {
  command   = "ssh-keygen"
  arguments = ["-F", local.acme_vm.tailscale_fqdn]
  # the host may be absent before bootstrap; the Dokku module requires a key when used
  allow_non_zero_exit_code = true
}

ephemeral "local_command" "app_vm_known_hosts_json" {
  command   = "jc"
  arguments = ["--known-hosts"]
  stdin     = ephemeral.local_command.app_vm_known_hosts.stdout
}
