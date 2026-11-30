# trust GitHub deployment identities and publish their enrollment settings
#
# GitHub signs short-lived runner identities so workflows can enroll without a reusable Tailscale secret
# https://tailscale.com/docs/integrations/github/github-action

resource "tailscale_federated_identity" "acme_github_deployment" {
  for_each = var.github_deployments

  description = "GitHub deployment ${each.key}"
  issuer      = "https://token.actions.githubusercontent.com"
  subject     = "repo:${each.value.repository}:ref:${each.value.ref}"
  scopes      = ["auth_keys"]
  tags        = [var.tags.ci]
  custom_claim_rules = {
    repository = each.value.repository
    ref        = each.value.ref
  }

  depends_on = [tailscale_acl.acme_access_policy]
}

# these values are public identifiers, saved for workflow configuration without Terraform outputs
resource "onepassword_item" "acme_github_deployment" {
  for_each = var.github_deployments

  vault    = var.OP_VAULT_UID
  title    = "Acme Corp Tailscale GitHub ${each.key}"
  category = "login"
  tags     = var.onepassword_managed_tags

  section {
    label = "oidc"
    field {
      label = "client-id"
      type  = "STRING"
      value = tailscale_federated_identity.acme_github_deployment[each.key].id
    }
    field {
      label = "audience"
      type  = "STRING"
      value = tailscale_federated_identity.acme_github_deployment[each.key].audience
    }
  }
}
