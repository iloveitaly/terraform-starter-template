# shared access-policy principals and protocol permissions
locals {
  admin_group  = "autogroup:admin"
  member_group = "autogroup:member"
  ssh_access   = "tcp:22"
}
