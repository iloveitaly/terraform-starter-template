# store and lock the shared deployment state in Cloudflare R2

terraform {
  backend "s3" {
    # changing the bucket or key requires a state migration
    bucket = "terraform-state"
    key    = "myapp/terraform.tfstate"
    # R2's S3-compatible endpoint uses the auto region
    # https://developers.cloudflare.com/r2/api/s3/api/
    region = "auto"

    # the Justfile resolves AWS_ACCESS_KEY_ID and AWS_SECRET_ACCESS_KEY before backend initialization
    endpoints = {
      s3 = "https://${var.CLOUDFLARE_ACCOUNT_ID}.r2.cloudflarestorage.com"
    }

    # skip AWS-only discovery and checks for the R2 S3-compatible endpoint
    use_path_style              = true
    skip_credentials_validation = true
    skip_metadata_api_check     = true
    skip_region_validation      = true
    skip_requesting_account_id  = true
    skip_s3_checksum            = true

    # Terraform's native S3 lockfile
    use_lockfile = true
  }

}
