# configure public application uploads and their CORS policy
#
# - uploaded photos have public read access and must stay separate from private downloads
# - bucket names are persistent storage identifiers; changing them requires migrating their contents
locals {
  photo_upload_buckets = {
    production = cloudflare_r2_bucket.acme_app_public_uploads
    test       = cloudflare_r2_bucket.acme_app_test_uploads
  }

  # test fixtures expire after seven days
  test_upload_max_age_seconds = 7 * 24 * 60 * 60

  # a one-hour preflight cache avoids repeating the CORS request for each upload
  # https://developers.cloudflare.com/r2/buckets/cors/
  photo_upload_cors_max_age_seconds = 3600
}

resource "cloudflare_r2_bucket" "acme_app_public_uploads" {
  account_id = var.CLOUDFLARE_ACCOUNT_ID
  name       = "myapp-public-uploads"
}

# presigned uploads use the S3 endpoint; this domain provides permanent image read URLs
resource "cloudflare_r2_custom_domain" "acme_app_public_uploads" {
  account_id  = var.CLOUDFLARE_ACCOUNT_ID
  bucket_name = cloudflare_r2_bucket.acme_app_public_uploads.name
  domain      = var.acme_app_public_uploads_domain
  zone_id     = data.cloudflare_zone.acme.id
  enabled     = true
}

# browser PUT uploads trigger a preflight even when the URL already contains a valid signature
resource "cloudflare_r2_bucket_cors" "acme_app_public_uploads" {
  account_id  = var.CLOUDFLARE_ACCOUNT_ID
  bucket_name = cloudflare_r2_bucket.acme_app_public_uploads.name
  rules = [{
    allowed = {
      methods = ["PUT"]
      origins = ["https://${var.production_app_hostname}"]
      headers = ["Content-Type"]
    }
    max_age_seconds = local.photo_upload_cors_max_age_seconds
  }]
}

resource "cloudflare_r2_bucket" "acme_app_test_uploads" {
  account_id = var.CLOUDFLARE_ACCOUNT_ID
  name       = "myapp-public-uploads-test"
}

resource "cloudflare_r2_custom_domain" "acme_app_test_uploads" {
  account_id  = cloudflare_r2_bucket.acme_app_test_uploads.account_id
  bucket_name = cloudflare_r2_bucket.acme_app_test_uploads.name
  domain      = "test-${var.acme_app_public_uploads_domain}"
  zone_id     = data.cloudflare_zone.acme.id
  enabled     = true
}

resource "cloudflare_r2_bucket_cors" "acme_app_test_uploads" {
  account_id  = cloudflare_r2_bucket.acme_app_test_uploads.account_id
  bucket_name = cloudflare_r2_bucket.acme_app_test_uploads.name
  rules = [{
    allowed = {
      methods = ["PUT"]
      # local and preview origins vary; each PUT still requires a signature for its object
      origins = ["*"]
      headers = ["Content-Type"]
    }
    max_age_seconds = local.photo_upload_cors_max_age_seconds
  }]
}

resource "cloudflare_r2_bucket_lifecycle" "acme_app_test_uploads" {
  account_id  = cloudflare_r2_bucket.acme_app_test_uploads.account_id
  bucket_name = cloudflare_r2_bucket.acme_app_test_uploads.name
  rules = [{
    id         = "Expire test uploads"
    conditions = { prefix = "" }
    enabled    = true
    delete_objects_transition = {
      condition = {
        type    = "Age"
        max_age = local.test_upload_max_age_seconds
      }
    }
    abort_multipart_uploads_transition = {
      condition = {
        type    = "Age"
        max_age = local.test_upload_max_age_seconds
      }
    }
  }]
}

resource "cloudflare_account_token" "acme_app_photo_uploads" {
  for_each   = local.photo_upload_buckets
  account_id = each.value.account_id
  name       = "${each.value.name}-uploads"

  policies = [{
    effect = "allow"
    permission_groups = [{
      id = one(data.cloudflare_account_api_token_permission_groups_list.r2_bucket_item_write.result).id
    }]
    # cloudflare scopes object access by account, jurisdiction, and bucket name
    # https://developers.cloudflare.com/r2/api/tokens/#access-policy
    resources = jsonencode({
      "com.cloudflare.edge.r2.bucket.${each.value.account_id}_${coalesce(each.value.jurisdiction, "default")}_${each.value.name}" = "*"
    })
  }]
}

resource "onepassword_item" "acme_app_photo_uploads" {
  for_each = local.photo_upload_buckets
  vault    = var.OP_VAULT_UID
  title    = "R2 Photo Uploads (${each.key})"
  category = "login"
  tags     = var.onepassword_managed_tags
  username = cloudflare_account_token.acme_app_photo_uploads[each.key].id

  # r2 uses the token ID and SHA-256 hash of its value as S3 credentials
  # https://developers.cloudflare.com/r2/api/tokens/#get-s3-api-credentials-from-an-api-token
  password_wo         = sha256(cloudflare_account_token.acme_app_photo_uploads[each.key].value)
  password_wo_version = tonumber(formatdate("YYYYMMDDhhmmss", cloudflare_account_token.acme_app_photo_uploads[each.key].issued_on))
}
