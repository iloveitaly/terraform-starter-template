# manage the logging pipeline in Dokku's Vector container
resource "dokku_global_logs" "acme_app_vector" {
  vector_running = true
}

resource "system_file" "acme_app_vector_config" {
  path = "/var/lib/dokku/data/logs/vector.json"
  # system_file has no write-only input, so the rendered tokens persist in state
  content_sensitive = templatefile("${path.module}/vector.json.tftpl", local.onepassword_secrets)
  # match the ownership and permissions Dokku uses for its generated config
  mode  = "600"
  user  = "dokku"
  group = "dokku"

  depends_on = [dokku_global_logs.acme_app_vector]
}
