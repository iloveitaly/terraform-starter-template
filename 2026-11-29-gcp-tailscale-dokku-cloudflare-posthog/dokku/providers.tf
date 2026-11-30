# configure the provider for app and service management on the Dokku host
terraform {
  required_providers {
    docker = {
      source = "registry.opentofu.org/kreuzwerker/docker"
    }
    local = {
      source = "hashicorp/local"
    }
    onepassword = {
      source = "1password/onepassword"
    }
    random = {
      source = "hashicorp/random"
    }
    system = {
      source = "neuspaces/system"
    }
    dokku = {
      # app network/image support is supplied by the local development override
      source = "aaronstillwell/dokku"
    }
  }
}

# connect to the VM's OpenSSH server over Tailscale so Dokku's authorized-key commands work
provider "dokku" {
  ssh_host = var.ssh_host
  # app commands run through the deployment account created by Dokku
  ssh_user = "dokku"
  # Dokku 0.38.34 exceeds the provider's declared tested range (<0.37); retain a warning
  fail_on_untested_version = false
}

# use administrator SSH for Docker API access on the host
provider "docker" {
  host = "ssh://${local.docker_ssh_target}"
  # BatchMode keeps plan and apply from hanging on SSH prompts
  # StrictHostKeyChecking requires a preverified host key and rejects changes
  # ControlPath=none lets the Docker connection pick up newly granted group membership
  ssh_opts = ["-o", "BatchMode=yes", "-o", "StrictHostKeyChecking=yes", "-o", "ControlPath=none"]
}

provider "system" {
  sudo = true

  ssh {
    host           = var.ssh_host
    user           = var.docker_ssh_user
    agent          = true
    agent_identity = trimspace(file(var.vm_ssh_identity_file))
    host_key       = var.vm_ssh_host_key
  }
}
