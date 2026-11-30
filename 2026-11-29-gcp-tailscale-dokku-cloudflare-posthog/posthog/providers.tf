# declare the posthog provider inherited from the shared root
terraform {
  required_providers {
    posthog = {
      source = "posthog/posthog"
    }
  }
}
