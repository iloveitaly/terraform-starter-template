# Resend Email DNS Configuration for Cloudflare
# This Terraform configuration sets up DNS records for Resend email service

variable "email_subdomain" {
  description = "Subdomain for email sending (e.g., mail, notifications, updates)"
  type        = string
  default     = "mail"
}

variable "resend_region" {
  description = "Resend/AWS SES region"
  type        = string
  default     = "us-east-1"
  validation {
    condition = contains([
      "us-east-1", "us-west-2", "eu-west-1", "eu-central-1",
      "ap-south-1", "ap-southeast-2", "sa-east-1"
    ], var.resend_region)
    error_message = "Region must be a valid AWS SES region."
  }
}


# Local values for constructing record names
locals {
  email_domain   = "${var.email_subdomain}.${cloudflare_zone.main.name}"
  send_subdomain = "send.${var.email_subdomain}"
  dkim_selector  = "resend._domainkey.${var.email_subdomain}"

  # AWS SES feedback hostnames by region
  feedback_hostnames = {
    us-east-1      = "feedback-smtp.us-east-1.amazonses.com"
    us-west-2      = "feedback-smtp.us-west-2.amazonses.com"
    eu-west-1      = "feedback-smtp.eu-west-1.amazonses.com"
    eu-central-1   = "feedback-smtp.eu-central-1.amazonses.com"
    ap-south-1     = "feedback-smtp.ap-south-1.amazonses.com"
    ap-southeast-2 = "feedback-smtp.ap-southeast-2.amazonses.com"
    sa-east-1      = "feedback-smtp.sa-east-1.amazonses.com"
  }

  feedback_hostname = local.feedback_hostnames[var.resend_region]
}

# =============================================================================
# REQUIRED DNS RECORDS FOR RESEND
# =============================================================================

# MX Record - Handles bounce and complaint feedback
resource "cloudflare_dns_record" "resend_mx" {
  zone_id  = cloudflare_zone.main.id
  name     = local.send_subdomain
  type     = "MX"
  content  = local.feedback_hostname
  priority = 10
  ttl      = 1 # Auto TTL

  comment = "Resend email service - bounce/complaint feedback"
}

# SPF Record - Authorizes Resend to send emails
resource "cloudflare_dns_record" "resend_spf" {
  zone_id = cloudflare_zone.main.id
  name    = local.send_subdomain
  type    = "TXT"
  content = "v=spf1 include:amazonses.com ~all"
  ttl     = 1 # Auto TTL

  comment = "Resend email service - SPF record for sender authorization"
}

# DKIM Record - Email signature verification
# Note: You'll need to get this value from Resend dashboard after adding your domain
resource "cloudflare_dns_record" "resend_dkim" {
  count = 1

  zone_id = cloudflare_zone.main.id
  name    = local.dkim_selector
  type    = "TXT"
  content = "p=REPLACE_WITH_RESEND_DKIM_PUBLIC_KEY"
  ttl     = 1 # Auto TTL

  comment = "Resend email service - DKIM public key for email signature verification"
}

# =============================================================================
# RECOMMENDED DNS RECORDS
# =============================================================================

# DMARC Record - Email authentication policy (recommended)
resource "cloudflare_dns_record" "dmarc_policy" {
  zone_id = cloudflare_zone.main.id
  name    = "_dmarc"
  type    = "TXT"
  content = "v=DMARC1; p=none; rua=mailto:dmarc-reports@${cloudflare_zone.main.name}"
  ttl     = 1 # Auto TTL

  comment = "DMARC policy for email authentication - monitoring mode"
}

# Optional: Root domain SPF record (if you want to protect the main domain)
# resource "cloudflare_dns_record" "root_spf" {
#   count = 1

#   zone_id = cloudflare_zone.main.id
#   name    = "@"
#   type    = "TXT"
#   content = "v=spf1 -all"
#   ttl     = 1 # Auto TTL

#   comment = "Root domain SPF - denies all email sending from root domain"
# }

# =============================================================================
# OUTPUTS
# =============================================================================

output "email_domain" {
  description = "The email domain configured for Resend"
  value       = local.email_domain
}

output "dns_records_created" {
  description = "List of DNS records created for Resend"
  value = {
    mx_record    = "${local.send_subdomain} MX ${local.feedback_hostname}"
    spf_record   = "${local.send_subdomain} TXT v=spf1 include:amazonses.com ~all"
    dkim_record  = "${local.dkim_selector} TXT p=REPLACE_WITH_RESEND_DKIM_PUBLIC_KEY..."
    dmarc_record = "_dmarc TXT v=DMARC1; p=none; rua=mailto:dmarc-reports@${cloudflare_zone.main.name}"
  }
}

output "resend_setup_instructions" {
  description = "Next steps for completing Resend setup"
  value       = <<-EOT

  🚀 Next Steps to Complete Resend Setup:

  1. Add domain in Resend:
     - Go to https://resend.com/domains/add
     - Enter: ${local.email_domain}
     - Select region: ${var.resend_region}

  2. Get DKIM key from Resend dashboard and update Terraform:
     - After adding domain, copy the DKIM public key
     - Set the dkim_public_key variable and re-run terraform apply

  3. Verify domain in Resend dashboard:
     - Click "I've added the records" in Resend
     - Wait for verification (can take up to 24 hours)

  4. Test email sending:
     - Use your Resend API key (e.g. re_xxxxxxxxxxxxxxxxxxxxxxxx)
     - Send from: noreply@${local.email_domain}

  Your email domain will be: ${local.email_domain}
  EOT
}

# Example usage outputs
output "example_from_addresses" {
  description = "Example email addresses you can send from"
  value = [
    "noreply@${local.email_domain}",
    "notifications@${local.email_domain}",
    "support@${local.email_domain}",
    "team@${local.email_domain}"
  ]
}
