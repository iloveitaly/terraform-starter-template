# encrypt deployment state before upload to R2 and encrypt saved plans

terraform {
  encryption {
    key_provider "pbkdf2" "deployment" {
      passphrase = var.STATE_ENCRYPTION_PASSPHRASE
    }

    method "aes_gcm" "deployment" {
      keys = key_provider.pbkdf2.deployment
    }

    state {
      method   = method.aes_gcm.deployment
      enforced = true
    }

    # saved plans contain state snapshots and input values
    plan {
      method   = method.aes_gcm.deployment
      enforced = true
    }
  }
}
