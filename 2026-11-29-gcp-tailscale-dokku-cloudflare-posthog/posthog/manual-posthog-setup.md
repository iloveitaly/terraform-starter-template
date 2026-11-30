# Manual PostHog setup

The alert configuration targets [PostHog US Cloud project `123456`](https://us.posthog.com/project/123456/).

## Create the API key

1. Open [Personal API keys](https://us.posthog.com/settings/user-api-keys) in PostHog and click **Create a personal API key**. Name it `MyApp Terraform alerts`.
2. Under **Organization & project access**, limit the key to the project with ID `123456`.
3. Select the write scopes below for resources OpenTofu creates or updates. The transaction and activity alerts use `insight:write`, `alert:write`, and `hog_function:write`. The log alert and its Slack destination use `logs:write`. Write includes read access. [PostHog API scopes](https://posthog.com/docs/api/scopes)

   | Resource | Read and import | Manage changes |
   | --- | --- | --- |
   | Insights | `insight:read` | `insight:write` |
   | Insight alerts | `alert:read` | `alert:write` |
   | Insight alert Slack destinations | `hog_function:read` | `hog_function:write` |
   | Log alerts and their destinations | `logs:read` | `logs:write` |

4. Copy the key when PostHog displays it. In the **MyApp** vault, store it in **Posthog Keys** (`posthogkeysuuid00000000007`) under `keys/terraform` as a concealed field. Use the tags `user-created` and `prod` for this manually maintained item. Verify that the [existing 1Password service account](../manual-1password-setup.md#vault-and-local-access) can read it.

Keep the key in its own item. The Cloudflare and Dokku configurations read the existing **PostHog MyApp** item through stateful data sources, so adding the management key there could put it in OpenTofu state. The PostHog provider can take the key from an ephemeral 1Password read. [Provider authentication](https://posthog.com/docs/terraform#authenticate)

## Verify alert access

Send the key as an `Authorization: Bearer` header to the private API at `https://us.posthog.com`.

| Alert type | Read-only request |
| --- | --- |
| Insight alerts | `GET /api/projects/123456/alerts/` ([API reference](https://posthog.com/docs/api/alerts)) |
| Insight alert Slack destinations | `GET /api/projects/123456/hog_functions/<function-id>/` ([API reference](https://posthog.com/docs/api/hog-functions)) |
| Log alerts, if `logs:read` is enabled | `GET /api/projects/123456/logs/alerts/` ([API reference](https://posthog.com/docs/api/logs)) |

Each authorized request should return HTTP `200`. Follow any pagination links to capture the full inventory.

## Review the managed alerts

1. From `infra/`, run `just _tofu init` to install the pinned PostHog provider.
2. Review `just _tofu plan -target=module.posthog`. The shared state contains the two imported insight alerts and their two Slack destinations. The alerts reference the saved PostHog insights by ID.
3. Review and apply through the [shared infrastructure workflow](../README.md#operator-verification).
