# configure daily Dokku PostgreSQL backups to private R2 storage and report successful uploads
resource "dokku_postgres_backup" "acme_app" {
  service_name = dokku_postgres_service.acme_app_postgres.name
  bucket       = var.database_backup_destination.bucket
  endpoint_url = var.database_backup_destination.endpoint_url

  # R2 uses the auto region and AWS Signature Version 4
  # https://developers.cloudflare.com/r2/api/s3/api/
  region            = "auto"
  signature_version = "s3v4"

  # run daily at 03:00 in the Dokku host's UTC cron timezone
  schedule = "0 3 * * *"

  access_key_id_wo     = var.database_backup_credentials.access_key_id
  secret_access_key_wo = var.database_backup_credentials.secret_access_key
  credentials_version  = var.database_backup_credentials.version
}

resource "terraform_data" "acme_postgres_backup_heartbeat" {
  triggers_replace = {
    instance_id  = var.vm_instance_id
    service_name = dokku_postgres_backup.acme_app.service_name
    bucket       = dokku_postgres_backup.acme_app.bucket
    # bump after rotating the push URL in the root locals
    url_version = 1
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
      set -eu
      trap 'rm -f -- "$0"' EXIT

      # encode the URL for shell-safe transport and decode it directly into Dokku's stdin
      printf '%s' '${base64encode(format("%s\n", var.postgres_backup_heartbeat_url))}' \
        | base64 -d \
        | sudo -n dokku backup-heartbeat:set postgres \
          "${self.triggers_replace.service_name}" "${self.triggers_replace.bucket}"
    EOT
    ]
  }
}
