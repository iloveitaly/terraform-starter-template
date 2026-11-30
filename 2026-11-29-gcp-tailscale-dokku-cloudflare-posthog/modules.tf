# compose company networking, VM provisioning, and application configuration in one state

# all child modules use the shared root backend and its guarded Justfile
module "cloudflare" {
  source = "./cloudflare"

  base_name                      = local.base_name
  company_domain                 = local.company_domain
  acme_app_public_uploads_domain = var.acme_app_public_uploads_domain
  production_app_hostname        = local.production_app_hostname
  lookup_service_ports           = local.lookup_service_ports
  CLOUDFLARE_ACCOUNT_ID          = var.CLOUDFLARE_ACCOUNT_ID
  OP_VAULT_UID                   = var.OP_VAULT_UID
  onepassword_managed_tags       = local.onepassword_managed_tags

  providers = {
    cloudflare  = cloudflare
    onepassword = onepassword
    random      = random
    terracurl   = terracurl.cloudflare
  }
}

module "posthog" {
  source = "./posthog"

  providers = {
    posthog = posthog
  }
}

module "tailscale" {
  source = "./tailscale"

  tags                     = local.tailscale_tags
  github_deployments       = local.tailscale_github_deployments
  OP_VAULT_UID             = var.OP_VAULT_UID
  onepassword_managed_tags = local.onepassword_managed_tags

  providers = {
    tailscale   = tailscale
    onepassword = onepassword
  }
}

module "gcp" {
  source = "./gcp"

  project_id                      = local.gcp_project_id
  base_name                       = local.base_name
  vm                              = local.acme_vm
  environment                     = local.environment
  admin_public_key                = var.ADMIN_PUBLIC_KEY
  external_agent_admin_public_key = var.EXTERNAL_AGENT_ADMIN_PUBLIC_KEY
  admin_email                     = local.admin_email
  retool_ssh_source_ranges        = local.retool_ssh_source_ranges
  tailscale_server_tags           = [local.tailscale_tags.server, local.tailscale_tags.application]
  external_agent_tailscale_tags   = [local.tailscale_tags.server, local.tailscale_tags.external_agent]

  external_agent_bootstrap = {
    tailscale_hostname       = local.agents_tailscale_hostname
    hermes_internal_username = local.hermes_dashboards.internal.account
    hermes_external_username = local.hermes_dashboards.external.account
    hermes_install_script    = local.hermes_install_script
  }

  providers = {
    cloudinit = cloudinit
    google    = google.vm["main"]
    tailscale = tailscale
  }

  # tag ownership and access policy must exist before the VM attempts enrollment
  depends_on = [module.tailscale]
}

module "agents" {
  source = "./agents"

  # use the configured tailnet suffix because device discovery can be deferred until apply
  ssh_host       = "${local.agents_tailscale_hostname}.${local.tailscale_dns_suffix}"
  ssh_user       = module.gcp.admin_username
  ssh_public_key = var.EXTERNAL_AGENT_ADMIN_PUBLIC_KEY
  vm_instance_id = module.gcp.external_agent_instance_id

  hermes_install = {
    script             = local.hermes_install_script
    lock_path          = local.hermes_install_lock_path
    auth_relative_path = local.hermes_dashboard_auth_relative_path
  }

  hermes_dashboards        = local.hermes_dashboards
  OP_VAULT_UID             = var.OP_VAULT_UID
  onepassword_managed_tags = local.onepassword_managed_tags

  providers = {
    local       = local
    onepassword = onepassword
    random      = random
  }
}

# the SSH-based provider needs a running, enrolled host before it can manage applications
# exclude this module during bootstrap because its providers connect during planning
module "dokku" {
  source = "./dokku"

  base_name                = local.base_name
  cloudflared_tunnel_token = module.cloudflare.acme_vm_tunnel_token
  docker_ssh_user          = module.gcp.admin_username
  production_app_hostname  = local.production_app_hostname
  lookup_service_ports     = local.lookup_service_ports
  onepassword_managed_tags = local.onepassword_managed_tags
  OP_VAULT_UID             = var.OP_VAULT_UID
  retool_ssh_public_key    = trimspace(file("${path.module}/retool.pub"))
  retool_ssh_source_ranges = local.retool_ssh_source_ranges
  ssh_host                 = module.gcp.acme_app_host
  vm_instance_id           = module.gcp.acme_app_instance_id

  # the system provider pins one key and prefers the VM's ECDSA key
  vm_ssh_host_key = concat([
    for entry in jsondecode(ephemeral.local_command.app_vm_known_hosts_json.stdout) :
    "${entry.type} ${entry.key}" if entry.marker == null && entry.type == "ecdsa-sha2-nistp256"
  ], [""])[0]

  # jc returns one config object with an array of all effective IdentityFile entries
  vm_ssh_identity_file = format("%s.pub", trimsuffix(
    pathexpand(one(jsondecode(ephemeral.local_command.app_vm_ssh_config_json.stdout)[0].identityfile)),
    ".pub",
  ))

  postgres_backup_heartbeat_url = local.postgres_backup_heartbeat_url
  database_backup_destination   = module.cloudflare.database_backup_destination
  database_backup_credentials   = module.cloudflare.database_backup_credentials
}
