# manage the private R2 destination and retention for Dokku PostgreSQL backups

# the private bucket has no public domain and its deployed name scopes the backup credential
resource "cloudflare_r2_bucket" "acme_app_database_backups" {
  account_id = var.CLOUDFLARE_ACCOUNT_ID
  name       = "myapp-database-backups"
}

data "cloudflare_account_api_token_permission_groups_list" "r2_bucket_item_write" {
  account_id = var.CLOUDFLARE_ACCOUNT_ID
  # the bucket-level permission allows Dokku to read, write, and list backup objects
  name = "Workers R2 Storage Bucket Item Write"
}

resource "cloudflare_account_token" "acme_app_database_backups" {
  account_id = cloudflare_r2_bucket.acme_app_database_backups.account_id
  name       = "${cloudflare_r2_bucket.acme_app_database_backups.name}-dokku"

  policies = [{
    effect = "allow"
    permission_groups = [{
      id = one(data.cloudflare_account_api_token_permission_groups_list.r2_bucket_item_write.result).id
    }]
    # scope S3 access to this bucket's account, jurisdiction, and name
    # https://developers.cloudflare.com/r2/api/tokens/#access-policy
    resources = jsonencode({
      "com.cloudflare.edge.r2.bucket.${var.CLOUDFLARE_ACCOUNT_ID}_${coalesce(cloudflare_r2_bucket.acme_app_database_backups.jurisdiction, "default")}_${cloudflare_r2_bucket.acme_app_database_backups.name}" = "*"
    })
  }]
}

resource "cloudflare_r2_bucket_lifecycle" "acme_app_database_backups" {
  account_id  = cloudflare_r2_bucket.acme_app_database_backups.account_id
  bucket_name = cloudflare_r2_bucket.acme_app_database_backups.name

  # keep R2's seven-day cleanup for unfinished uploads; the Worker rotates completed archives
  # https://developers.cloudflare.com/r2/buckets/object-lifecycles/
  rules = [{
    id         = "Default Multipart Abort Rule"
    enabled    = true
    conditions = { prefix = "" }
    abort_multipart_uploads_transition = {
      condition = {
        type    = "Age"
        max_age = 604800
      }
    }
  }]
}

resource "cloudflare_worker" "myapp_database_backup_retention" {
  account_id = var.CLOUDFLARE_ACCOUNT_ID
  # identify the maintenance Worker independently of the Dokku deployment
  name          = "myapp-database-backup-retention"
  observability = local.worker_observability

  # the cron handler uses a private R2 binding and has no HTTP entry point
  subdomain = {
    enabled          = false
    previews_enabled = false
  }
}

resource "cloudflare_worker_version" "myapp_database_backup_retention" {
  account_id = var.CLOUDFLARE_ACCOUNT_ID
  worker_id  = cloudflare_worker.myapp_database_backup_retention.id
  # the compatibility date controls the runtime features enabled for the retention Worker
  # https://developers.cloudflare.com/workers/configuration/compatibility-dates/
  compatibility_date = "2026-11-19"
  main_module        = local.database_backup_retention_worker_module

  modules = [{
    name         = local.database_backup_retention_worker_module
    content_file = "${path.module}/${local.database_backup_retention_worker_module}"
    content_type = "application/javascript+module"
  }]

  bindings = [
    {
      name        = "BACKUP_BUCKET"
      type        = "r2_bucket"
      bucket_name = cloudflare_r2_bucket.acme_app_database_backups.name
    },
    {
      name = "BACKUP_PREFIX"
      type = "plain_text"
      text = "${local.database_backup_prefix}/"
    },
  ]
}

resource "cloudflare_workers_deployment" "myapp_database_backup_retention" {
  account_id  = var.CLOUDFLARE_ACCOUNT_ID
  script_name = cloudflare_worker.myapp_database_backup_retention.name
  strategy    = "percentage"

  # send every invocation to the single configured version
  versions = [{
    version_id = cloudflare_worker_version.myapp_database_backup_retention.id
    percentage = 100
  }]
}

resource "cloudflare_workers_cron_trigger" "myapp_database_backup_retention" {
  account_id  = var.CLOUDFLARE_ACCOUNT_ID
  script_name = cloudflare_worker.myapp_database_backup_retention.name
  # run at 12:00 UTC, nine hours after the scheduled database backup starts
  # https://developers.cloudflare.com/workers/configuration/cron-triggers/
  schedules = [{ cron = "0 12 * * *" }]

  depends_on = [
    cloudflare_r2_bucket_lifecycle.acme_app_database_backups,
    cloudflare_workers_deployment.myapp_database_backup_retention,
  ]
}

output "database_backup_destination" {
  description = "R2 bucket prefix and S3 endpoint used by Dokku's PostgreSQL backups"
  value = {
    # the S3 endpoint belongs to the account and excludes the bucket name
    # https://developers.cloudflare.com/r2/api/s3/api/
    bucket       = "${cloudflare_r2_bucket.acme_app_database_backups.name}/${local.database_backup_prefix}"
    endpoint_url = "https://${cloudflare_r2_bucket.acme_app_database_backups.account_id}.r2.cloudflarestorage.com"
  }
}

output "database_backup_credentials" {
  description = "Bucket-scoped S3 credentials and rotation version used by Dokku"
  sensitive   = true
  value = {
    # R2 uses the token ID and the SHA-256 hash of its value for S3 authentication
    # https://developers.cloudflare.com/r2/api/tokens/#get-s3-api-credentials-from-an-api-token
    access_key_id     = cloudflare_account_token.acme_app_database_backups.id
    secret_access_key = sha256(cloudflare_account_token.acme_app_database_backups.value)
    # use 48 bits of the token ID to detect rotation and reserve version 1 for the manually provisioned key
    version = parseint(substr(cloudflare_account_token.acme_app_database_backups.id, 0, 12), 16) + 2
  }
}
