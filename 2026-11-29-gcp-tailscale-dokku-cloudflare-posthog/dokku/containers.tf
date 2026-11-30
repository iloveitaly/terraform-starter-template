# configure the shared Docker stack and its host services
locals {
  vm_container_compose = templatefile("${path.module}/compose.yaml.tftpl", {
    stack_name         = var.base_name
    network_name       = local.acme_network
    internal_tld       = local.acme_tld
    geoip_port         = var.lookup_service_ports.geoip
    zipcodes_port      = var.lookup_service_ports.zipcodes
    tunnel_token_file  = local.cloudflared_tunnel_token_file
    tunnel_token_owner = "${local.cloudflared_user_id}:${local.cloudflared_user_id}"
  })
}

resource "terraform_data" "acme_app_container_access" {
  triggers_replace = {
    instance_id = var.vm_instance_id
    ssh_target  = local.docker_ssh_target
    command     = "sudo -n usermod -aG docker ${var.docker_ssh_user}"
  }

  connection {
    host           = var.ssh_host
    user           = var.docker_ssh_user
    host_key       = var.vm_ssh_host_key
    agent          = true
    agent_identity = var.vm_ssh_identity_file
  }

  provisioner "remote-exec" {
    inline = [self.triggers_replace.command]
  }
}

resource "terraform_data" "acme_app_reverse_proxy" {
  triggers_replace = {
    instance_id     = var.vm_instance_id
    ssh_target      = local.docker_ssh_target
    compose_project = docker_compose.acme_app_services.id
  }

  connection {
    host           = var.ssh_host
    user           = var.docker_ssh_user
    host_key       = var.vm_ssh_host_key
    agent          = true
    agent_identity = var.vm_ssh_identity_file
  }

  provisioner "remote-exec" {
    inline = [<<-EOT
      sudo -n sh -se <<'REMOTE'
        dokku proxy:set --global type caddy
        app="${dokku_app.acme_app.name}"
        # clear the explicit override so the app inherits the global setting
        dokku proxy:set "$app" type
        # cloudflare redirects browser http to https before reaching the tunnel
        dokku caddy:labels:add "$app" caddy.reverse_proxy.header_up "X-Forwarded-Proto https"
        systemctl disable --now nginx.service
        # dokku caddy:start invokes docker compose on the vm
        dokku caddy:start
      REMOTE
    EOT
    ]
  }
}

resource "local_file" "acme_app_service_compose" {
  content = local.vm_container_compose

  # the provider only reconciles Compose when its config path changes
  filename = abspath("${path.root}/.terraform/vm-containers-${sha256(local.vm_container_compose)}.yaml")
}

resource "docker_compose" "acme_app_services" {
  project_name = var.base_name
  config_paths = [local_file.acme_app_service_compose.filename]
  # release port 80 from the old caddy service before dokku starts its proxy
  remove_orphans = true

  # Dokku creates the external network and host setup creates the tunnel token file
  depends_on = [dokku_app.acme_app, terraform_data.acme_app_tunnel_reload]
}
