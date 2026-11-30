# manage the company tailnet's access policy and MagicDNS
#
# this resource manages the complete policy using Tailscale grants
# https://tailscale.com/docs/features/access-control/grants

resource "tailscale_acl" "acme_access_policy" {
  # import the new company's initial policy before applying; never adopt a personal tailnet implicitly
  overwrite_existing_content = false
  reset_acl_on_destroy       = false

  acl = jsonencode({
    externalTailnets = {
      partner = {
        # collaborator-provided tailnet ID; his policy exposes only group:acme-operators to our company
        # https://tailscale.com/docs/features/declarative-node-sharing#configure-the-sharing-tailnet
        externalID = "T00000000022CNTRL"
        # accept connections from his tailnet; grants below limit the reachable servers and ports
        allowIncomingConnections = true
      }
    }

    tagOwners = {
      (var.tags.application)    = [local.admin_group, var.tags.terraform]
      (var.tags.external_agent) = [local.admin_group, var.tags.terraform]
      (var.tags.server)         = [local.admin_group, var.tags.terraform]
      (var.tags.ci)             = [local.admin_group, var.tags.terraform]
      (var.tags.terraform)      = [local.admin_group]
    }

    grants = [
      {
        # grant all tailnet member accounts full network access without weakening tagged-device isolation
        src = [local.member_group]
        dst = ["*"]
        ip  = ["*"]
      },
      {
        # external operators and individual share recipients get SSH and HTTP/HTTPS across company servers
        # individual share recipients (`autogroup:shared`) can reach only nodes they accepted
        # https://tailscale.com/docs/features/declarative-node-sharing#configure-the-sharing-tailnet
        # https://tailscale.com/docs/features/sharing#sharing-and-access-control-policies
        src = ["group://partner/acme-operators", "autogroup:shared"]
        dst = [var.tags.server, var.tags.application, var.tags.external_agent]
        ip  = [local.ssh_access, "tcp:80", "tcp:443"]
      },
      {
        src = [var.tags.ci]
        dst = [var.tags.application]
        ip  = [local.ssh_access]
      },
    ]

    # these API-validated policy tests guard against accidentally exposing databases to CI
    tests = [
      {
        src    = var.tags.ci
        accept = ["${var.tags.application}:22"]
        # deployment runners must not inherit access to the separate agent host
        deny = [
          "${var.tags.application}:80", "${var.tags.application}:443", "${var.tags.application}:5432", "${var.tags.application}:6379",
          "${var.tags.external_agent}:22", "${var.tags.external_agent}:80", "${var.tags.external_agent}:443",
        ]
      },
      {
        # external agents work with external services, not the application VM's private services
        src  = var.tags.external_agent
        deny = ["${var.tags.application}:22", "${var.tags.application}:80", "${var.tags.application}:443", "${var.tags.application}:5432", "${var.tags.application}:6379"]
      },
    ]
  })
}

# stable hostnames let deployment clients find servers without copying their Tailscale IPs
resource "tailscale_dns_preferences" "acme_magic_dns" {
  magic_dns = true
}
