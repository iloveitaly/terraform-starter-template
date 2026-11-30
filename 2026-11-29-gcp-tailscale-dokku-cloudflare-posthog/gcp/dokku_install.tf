# install the Docker engine and Dokku prerequisites for the SSH-based application provider
#
# - the pinned installer supports Ubuntu 26.04 and inline SSH public keys
#   https://github.com/iloveitaly/terraform-dokku-install/commit/75834bbcb266b444289f64cbce80d72558d56b0b
# - the installer owns packages, plugins, and the Dokku deployment key
# - dokku_hostname is the global vhost; the app's public domain is set on dokku_app
# - administrator SSH authenticates through the local agent selected by SSH_AUTH_SOCK

module "acme_app_dokku_install" {
  source = "git::https://github.com/iloveitaly/terraform-dokku-install.git?ref=75834bbcb266b444289f64cbce80d72558d56b0b"

  ssh_host             = var.vm.tailscale_fqdn
  ssh_user             = local.admin_username
  server_id            = google_compute_instance.acme_app.instance_id
  dokku_ssh_public_key = var.admin_public_key

  # keep the existing global vhost after DNS retirement because changing it reruns Dokku provisioning
  dokku_hostname = "app.example.com"

  # the installer requires an explicit host-key file because it bypasses local SSH config
  ssh_known_hosts_path = "~/.ssh/known_hosts"
  # release: https://github.com/dokku/dokku/releases/tag/v0.38.34
  dokku_version = "0.38.34"

  dokku_plugin_definitions = {
    postgres = { url = "https://github.com/dokku/dokku-postgres.git" }
    redis    = { url = "https://github.com/dokku/dokku-redis.git" }
    backup-heartbeat = {
      url = "https://github.com/iloveitaly/dokku-backup-heartbeat.git"
      # pin the reviewed post-backup hook and stdin-only configuration command
      revision = "9fe7b25b7b49c4c3f1d5104ca3a8712c4dd2876e"
    }
  }

  # cap logs so containers cannot consume the SSD holding PostgreSQL data
  # retain at most three 10 MiB files per container: https://docs.docker.com/engine/logging/drivers/json-file/
  docker_daemon_config = jsonencode({
    "log-driver" = "json-file"
    "log-opts"   = { "max-size" = "10m", "max-file" = "3" }
  })
}
