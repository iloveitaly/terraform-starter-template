# authorize reads of private R2 objects through the R2 Worker
#
# - the backend mints prefix-scoped HS256 tokens and clients send one with every object request
# - see r2_download_worker.js for the request contract

# shared HS256 secret: the worker verifies with it, the backend signs with it (via 1password below)
resource "random_password" "myapp_download_jwt_secret" {
  # 64 random alphanumeric characters exceed the minimum key size for HS256
  # https://www.rfc-editor.org/rfc/rfc7518#section-3.2
  length  = 64
  special = false
}

resource "cloudflare_worker" "myapp_download_proxy" {
  account_id    = var.CLOUDFLARE_ACCOUNT_ID
  name          = "r2-download"
  observability = local.worker_observability
}

resource "cloudflare_worker_version" "myapp_download_proxy" {
  account_id         = var.CLOUDFLARE_ACCOUNT_ID
  worker_id          = cloudflare_worker.myapp_download_proxy.id
  compatibility_date = local.worker_compatibility_date
  main_module        = "r2_download_worker.js"

  # the provider tracks content_file in state, so moving the source can publish a new version
  modules = [{
    name         = "r2_download_worker.js"
    content_file = "${path.module}/r2_download_worker.js"
    content_type = "application/javascript+module"
  }]

  bindings = [
    {
      name        = "BUCKET"
      type        = "r2_bucket"
      bucket_name = cloudflare_r2_bucket.myapp_downloads.name
    },
    {
      name = "JWT_SECRET"
      type = "secret_text"
      text = random_password.myapp_download_jwt_secret.result
    },
  ]
}

resource "cloudflare_workers_deployment" "myapp_download_proxy" {
  account_id  = var.CLOUDFLARE_ACCOUNT_ID
  script_name = cloudflare_worker.myapp_download_proxy.name
  strategy    = "percentage"

  versions = [{
    version_id = cloudflare_worker_version.myapp_download_proxy.id
    percentage = 100
  }]
}

resource "cloudflare_workers_custom_domain" "myapp_download_proxy" {
  account_id = var.CLOUDFLARE_ACCOUNT_ID
  zone_id    = data.cloudflare_zone.acme.id
  service    = cloudflare_worker.myapp_download_proxy.name

  hostname = local.hosts.downloads

  depends_on = [cloudflare_workers_deployment.myapp_download_proxy]
}

# the backend reads DOWNLOAD_JWT_SECRET from this item's authorization/jwt-security field
resource "onepassword_item" "myapp_download_signing" {
  vault    = var.OP_VAULT_UID
  title    = "R2 Download Worker"
  category = "login"
  tags     = var.onepassword_managed_tags

  section {
    label = "authorization"

    field {
      label = "jwt-security"
      type  = "CONCEALED"
      value = random_password.myapp_download_jwt_secret.result
    }
  }
}
