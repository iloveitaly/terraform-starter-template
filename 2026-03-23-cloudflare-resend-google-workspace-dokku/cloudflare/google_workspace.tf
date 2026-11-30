# Temporary teardown-only provider configuration.
#
# The group resources formerly in this file have been removed so the next full
# `tofu apply` destroys them. Keep this provider and its required-provider entry
# until that apply succeeds; Terraform/OpenTofu needs it to delete the resources
# already stored in state. Then delete this file and the googleworkspace entry in
# providers.tf.
# https://github.com/SamuZad/terraform-provider-googleworkspace
provider "googleworkspace" {
  # credentials             = "./impersonation-config.json"
  # credentials             = "~/.config/gcloud/application_default_credentials.json"
  credentials             = "./service-account.json"

  # `gcloud organizations list`
  customer_id             = "C00000000"

  # must be a admin account for the domain
  impersonated_user_email = "admin@example.com"

  # https://developers.google.com/identity/protocols/oauth2/scopes
  oauth_scopes = [
    "https://www.googleapis.com/auth/admin.directory.group",
    "https://www.googleapis.com/auth/admin.directory.group.member",
    "https://www.googleapis.com/auth/apps.groups.settings"
    # "https://www.googleapis.com/auth/admin.directory.userschema",

    # Add scopes as needed
  ]
}
