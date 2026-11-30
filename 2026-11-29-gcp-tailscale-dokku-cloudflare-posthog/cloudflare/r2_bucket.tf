# store private downloadable assets in R2

# TODO: Bring the legacy dashboard-created R2 token into Terraform:
# - Spin up a `cloudflare_account_token` scoped to this bucket (Object Read & Write or even 2 token one to write second to read).
#   Note: Importing the old token won't work since Cloudflare locks down `value` after creation.
# - Derive S3 creds: set `access_key_id = token.id` and hash out `secret_access_key = sha256(token.value)`.
# - Stash both credentials in a Terraform-managed 1Password item.
# - Swap in the new credentials across `env/*.sh` (`R2_ACCESS_KEY_ID` / `R2_SECRET_ACCESS_KEY`).
# - Wipe out the old dashboard token once cut over.
# Prereq: The Terraform runner token needs "Account API Tokens: Edit" dialed in.


resource "cloudflare_r2_bucket" "myapp_downloads" {
  account_id = var.CLOUDFLARE_ACCOUNT_ID
  name       = "private-downloads"
}

# explicitly keeps the r2.dev public URL off - the whole point of the worker is that nothing in
# this bucket is reachable without a signed token.
# no import block: the provider does not implement import for this resource, and it does not need
# one - "create" is a PUT to the bucket's single managed-domain setting, so applying it against the
# existing bucket just writes enabled=false
resource "cloudflare_r2_managed_domain" "myapp_downloads" {
  account_id  = var.CLOUDFLARE_ACCOUNT_ID
  bucket_name = cloudflare_r2_bucket.myapp_downloads.name
  enabled     = false
}
