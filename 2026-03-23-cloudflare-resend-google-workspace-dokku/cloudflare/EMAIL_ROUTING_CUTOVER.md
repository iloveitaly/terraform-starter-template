# example.com email-routing cutover

1. Change the `MyApp Cloudflare/global-api-key` 1Password item to a Global API
   Key owned by `admin@example.com`. That user must have access to the existing
   Cloudflare account and zone.
2. Run `tofu init`, then create only the destination addresses:

   ```sh
   tofu apply \
     -target='cloudflare_email_routing_address.destinations["alice"]' \
     -target='cloudflare_email_routing_address.destinations["bob"]'
   ```

3. Open and approve the two verification emails sent by Cloudflare. Do not run
   the full apply until both destinations show verified in Cloudflare.
4. Run `tofu plan` and review the root MX replacement, Email Routing resources,
   and destruction of `googleworkspace_group.support` and its settings. Run
   `tofu apply` only after the plan contains those expected changes.
5. Send mail to `alice@example.com`, `bob@example.com`, `hello@example.com`,
   and a random address at the domain. Confirm delivery respectively to Alice,
   Bob, Alice, and Alice.
6. After successful delivery, delete `google_workspace.tf`, remove the
   `googleworkspace` provider requirement from `providers.tf`, run `tofu init`
   to refresh the lock file, and remove the ignored Google service-account and
   impersonation files. Then cancel/remove `example.com` in Google Workspace.

Cloudflare Email Routing handles inbound email only. The existing Resend
`mail.example.com` resources are intentionally unchanged.
