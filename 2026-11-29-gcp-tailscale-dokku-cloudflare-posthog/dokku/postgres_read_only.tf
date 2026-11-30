# provision the read-only PostgreSQL login and its 1Password credentials
locals {
  postgres_read_only_username = "acme_read_only"
  postgres_container_name     = "dokku.postgres.${dokku_postgres_service.acme_app_postgres.name}"
  postgres_container_ip = split("/", one([
    for container in data.docker_network.acme_postgres.containers : container.ipv4_address
    if container.name == local.postgres_container_name
  ]))[0]

  postgres_read_only_sql = <<-SQL
    BEGIN;
    SELECT NOT EXISTS (
        SELECT 1 FROM pg_roles WHERE rolname = '${local.postgres_read_only_username}'
    ) AS create_role \gset
    \if :create_role
    CREATE ROLE ${local.postgres_read_only_username} WITH LOGIN;
    \endif
    \password ${local.postgres_read_only_username}
    $${password}
    $${password}
    GRANT CONNECT ON DATABASE :"database" TO ${local.postgres_read_only_username};
    GRANT USAGE ON SCHEMA public TO ${local.postgres_read_only_username};
    GRANT SELECT ON ALL TABLES IN SCHEMA public TO ${local.postgres_read_only_username};
    ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public
        GRANT SELECT ON TABLES TO ${local.postgres_read_only_username};
    COMMIT;
  SQL
}

# the Dokku service link creates the network that carries the app's database traffic
data "docker_network" "acme_postgres" {
  name = "${local.postgres_container_name}.${dokku_app.acme_app.name}"

  depends_on = [dokku_postgres_service_link.acme_app_postgres, terraform_data.acme_app_container_access]
}

resource "random_password" "acme_postgres_read_only" {
  # alphanumeric characters can be embedded in the downstream PostgreSQL connection URL
  length  = 32
  special = false
}

resource "onepassword_item" "acme_postgres_read_only" {
  vault    = var.OP_VAULT_UID
  title    = "Acme Corp Postgres Read Only User"
  category = "login"
  tags     = var.onepassword_managed_tags
  username = local.postgres_read_only_username
  password = random_password.acme_postgres_read_only.result

  section {
    label = "Connection"

    field {
      label = "container IP"
      type  = "STRING"
      value = local.postgres_container_ip
    }

    field {
      label = "Connection URL"
      type  = "CONCEALED"
      value = "postgresql://${local.postgres_read_only_username}:${random_password.acme_postgres_read_only.result}@${local.postgres_container_ip}:5432/${dokku_postgres_service.acme_app_postgres.name}"
    }

    field {
      label = "SSH username"
      type  = "STRING"
      value = var.docker_ssh_user
    }

    field {
      label = "SSH host"
      type  = "STRING"
      value = var.ssh_host
    }
  }
}

resource "terraform_data" "acme_postgres_read_only" {
  triggers_replace = {
    instance_id = var.vm_instance_id
    sql_script  = sha256(local.postgres_read_only_sql)
  }

  depends_on = [terraform_data.acme_app_container_access]

  lifecycle {
    replace_triggered_by = [
      dokku_postgres_service.acme_app_postgres,
      random_password.acme_postgres_read_only,
    ]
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

      # dokku uses the service name for both the container suffix and database name
      service=${dokku_postgres_service.acme_app_postgres.name}

      # base64 preserves the SQL and password prompt input when remote-exec writes the shell script
      printf '%s' '${base64encode(templatestring(local.postgres_read_only_sql, { password = onepassword_item.acme_postgres_read_only.password }))}' \
        | base64 -d \
        | docker exec -i "${local.postgres_container_name}" \
          psql -X -w -U postgres -d "$service" -v ON_ERROR_STOP=1 -v "database=$service"
    EOT
    ]
  }
}
