# share Hermes bootstrap inputs and preserve existing provisioning state when moving it to the agents module
locals {
  agents_tailscale_hostname           = "${local.base_name}-agents"
  hermes_dashboard_auth_relative_path = ".hermes/dashboard-auth.env"
  hermes_install_lock_path            = "/run/lock/hermes-install.lock"

  hermes_dashboards = {
    internal = {
      account = "hermes"
      prefix  = "/internal"
    }
    external = {
      account = "hermes-external"
      prefix  = "/external"
    }
  }

  hermes_install_script = templatefile("${path.module}/agents/install-hermes.sh", {
    hermes_internal_username            = local.hermes_dashboards.internal.account
    hermes_external_username            = local.hermes_dashboards.external.account
    hermes_internal_prefix              = local.hermes_dashboards.internal.prefix
    hermes_external_prefix              = local.hermes_dashboards.external.prefix
    hermes_dashboard_auth_relative_path = local.hermes_dashboard_auth_relative_path
    hermes_install_lock_path            = local.hermes_install_lock_path
    hermes_dashboard_password_hasher    = chomp(file("${path.module}/agents/hash_dashboard_password.py"))
  })
}

moved {
  from = module.gcp.terraform_data.acme_external_agent_hermes_account
  to   = module.agents.terraform_data.acme_external_agent_hermes_account
}

moved {
  from = module.gcp.onepassword_item.acme_hermes_dashboard
  to   = module.agents.onepassword_item.acme_hermes_dashboard
}
