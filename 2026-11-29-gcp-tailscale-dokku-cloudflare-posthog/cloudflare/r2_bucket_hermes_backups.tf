# manage the private R2 bucket, 30-day immutability lock, 1Password credentials, and retention Worker for Hermes backups
locals {
  # each Hermes OS account writes to its own prefix inside the shared backup bucket
  hermes_backup_prefixes = ["hermes", "hermes-external"]

  # Cloudflare's main-module name must match the uploaded file name
  hermes_backup_retention_worker_module = "r2_hermes_backup_retention_worker.js"
}

resource "cloudflare_r2_bucket" "acme_hermes_backups" {
  account_id = var.CLOUDFLARE_ACCOUNT_ID
  name       = "acme-hermes-backups"
}

# explicitly disable the r2.dev managed public domain so backups are never publicly reachable
resource "cloudflare_r2_managed_domain" "acme_hermes_backups" {
  account_id  = cloudflare_r2_bucket.acme_hermes_backups.account_id
  bucket_name = cloudflare_r2_bucket.acme_hermes_backups.name
  enabled     = false
}

resource "cloudflare_r2_bucket_lifecycle" "acme_hermes_backups" {
  account_id  = cloudflare_r2_bucket.acme_hermes_backups.account_id
  bucket_name = cloudflare_r2_bucket.acme_hermes_backups.name

  # abort incomplete multipart uploads after seven days; the Worker rotates completed archives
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

resource "cloudflare_r2_bucket_lock" "acme_hermes_backups" {
  account_id  = cloudflare_r2_bucket.acme_hermes_backups.account_id
  bucket_name = cloudflare_r2_bucket.acme_hermes_backups.name

  # R2 lacks a write-only S3 token permission, so lock uploaded archives for 30 days against deletion or overwrite
  # https://developers.cloudflare.com/r2/buckets/bucket-locks/
  rules = [{
    id      = "Lock Hermes backups for 30 days"
    enabled = true
    prefix  = ""
    condition = {
      type = "Age"
      # 30 days in seconds
      max_age_seconds = 30 * 24 * 60 * 60
    }
  }]
}

resource "cloudflare_account_token" "acme_hermes_backups" {
  account_id = cloudflare_r2_bucket.acme_hermes_backups.account_id
  name       = "${cloudflare_r2_bucket.acme_hermes_backups.name}-writer"

  policies = [{
    effect = "allow"
    permission_groups = [{
      id = one(data.cloudflare_account_api_token_permission_groups_list.r2_bucket_item_write.result).id
    }]
    # scope S3 access to this bucket's account, jurisdiction, and name
    # https://developers.cloudflare.com/r2/api/tokens/#access-policy
    resources = jsonencode({
      "com.cloudflare.edge.r2.bucket.${cloudflare_r2_bucket.acme_hermes_backups.account_id}_${coalesce(cloudflare_r2_bucket.acme_hermes_backups.jurisdiction, "default")}_${cloudflare_r2_bucket.acme_hermes_backups.name}" = "*"
    })
  }]
}

resource "onepassword_item" "acme_hermes_backups" {
  vault      = var.OP_VAULT_UID
  title      = "Acme Corp Hermes R2 Backup Tokens"
  category   = "login"
  tags       = var.onepassword_managed_tags
  note_value = "Bucket-scoped R2 S3 credentials for encrypted Hermes backups (30-day bucket lock enforced)."
  username   = cloudflare_account_token.acme_hermes_backups.id

  # R2 uses the token ID and the SHA-256 hash of its value for S3 authentication
  # https://developers.cloudflare.com/r2/api/tokens/#get-s3-api-credentials-from-an-api-token
  password_wo         = sha256(cloudflare_account_token.acme_hermes_backups.value)
  password_wo_version = tonumber(formatdate("YYYYMMDDhhmmss", cloudflare_account_token.acme_hermes_backups.issued_on))

  section {
    label = "r2"

    field {
      label = "bucket"
      type  = "STRING"
      value = cloudflare_r2_bucket.acme_hermes_backups.name
    }

    field {
      label = "endpoint-url"
      type  = "STRING"
      # the S3 endpoint belongs to the account and excludes the bucket name
      # https://developers.cloudflare.com/r2/api/s3/api/
      value = "https://${cloudflare_r2_bucket.acme_hermes_backups.account_id}.r2.cloudflarestorage.com"
    }

    field {
      label = "prefixes"
      type  = "STRING"
      value = join(",", local.hermes_backup_prefixes)
    }
  }
}

resource "cloudflare_worker" "acme_hermes_backup_retention" {
  account_id    = var.CLOUDFLARE_ACCOUNT_ID
  name          = "acme-hermes-backup-retention"
  observability = local.worker_observability

  # the cron handler uses a private R2 binding and has no HTTP entry point
  subdomain = {
    enabled          = false
    previews_enabled = false
  }
}

resource "cloudflare_worker_version" "acme_hermes_backup_retention" {
  account_id = var.CLOUDFLARE_ACCOUNT_ID
  worker_id  = cloudflare_worker.acme_hermes_backup_retention.id
  # pin the Workers runtime behavior as of deployment configuration
  # https://developers.cloudflare.com/workers/configuration/compatibility-dates/
  compatibility_date = "2026-11-21"
  main_module        = local.hermes_backup_retention_worker_module

  modules = [{
    name         = local.hermes_backup_retention_worker_module
    content_file = "${path.module}/${local.hermes_backup_retention_worker_module}"
    content_type = "application/javascript+module"
  }]

  bindings = [
    {
      name        = "BACKUP_BUCKET"
      type        = "r2_bucket"
      bucket_name = cloudflare_r2_bucket.acme_hermes_backups.name
    },
    {
      name = "BACKUP_PREFIXES"
      type = "plain_text"
      text = join(",", [for prefix in local.hermes_backup_prefixes : "${prefix}/"])
    },
  ]
}

resource "cloudflare_workers_deployment" "acme_hermes_backup_retention" {
  account_id  = var.CLOUDFLARE_ACCOUNT_ID
  script_name = cloudflare_worker.acme_hermes_backup_retention.name
  strategy    = "percentage"

  # send every invocation to the single configured version
  versions = [{
    version_id = cloudflare_worker_version.acme_hermes_backup_retention.id
    percentage = 100
  }]
}

resource "cloudflare_workers_cron_trigger" "acme_hermes_backup_retention" {
  account_id  = var.CLOUDFLARE_ACCOUNT_ID
  script_name = cloudflare_worker.acme_hermes_backup_retention.name
  # run daily at 12:00 UTC to prune expired backups after morning uploads settle
  # https://developers.cloudflare.com/workers/configuration/cron-triggers/
  schedules = [{ cron = "0 12 * * *" }]

  depends_on = [
    cloudflare_r2_bucket_lifecycle.acme_hermes_backups,
    cloudflare_r2_bucket_lock.acme_hermes_backups,
    cloudflare_workers_deployment.acme_hermes_backup_retention,
  ]
}
