# manage the cloudflared tunnel token file on the application VM
locals {
  cloudflared_tunnel_token_file = "/etc/acme/tunnel-token"
  # match the nonroot user used by the cloudflared container
  # https://github.com/cloudflare/cloudflared/blob/master/Dockerfile
  cloudflared_user_id = 65532
}

resource "system_folder" "acme_app_tunnel_config" {
  path  = dirname(local.cloudflared_tunnel_token_file)
  mode  = "700"
  user  = "root"
  group = "root"

  depends_on = [terraform_data.acme_app_container_access]
}

resource "system_file" "acme_app_tunnel_token" {
  path              = local.cloudflared_tunnel_token_file
  content_sensitive = var.cloudflared_tunnel_token
  mode              = "400"
  uid               = local.cloudflared_user_id
  gid               = local.cloudflared_user_id

  depends_on = [system_folder.acme_app_tunnel_config]
}

resource "terraform_data" "acme_app_tunnel_reload" {
  triggers_replace = var.vm_instance_id

  lifecycle {
    replace_triggered_by = [system_file.acme_app_tunnel_token]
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
      set -e
      # cloudflared reads the token at startup
      connector=$(docker ps -q --filter "name=^/${var.base_name}-cloudflared$")
      if [ -n "$connector" ]; then
        docker restart "$connector"
      fi
    EOT
    ]
  }

  depends_on = [system_file.acme_app_tunnel_token]
}
