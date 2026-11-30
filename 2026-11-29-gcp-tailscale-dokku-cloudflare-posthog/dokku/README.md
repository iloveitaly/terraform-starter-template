# Dokku configuration

This folder configures the Dokku app, PostgreSQL and Redis services, and their links. The local `aaronstillwell/dokku` provider connects as `dokku` using the deployment key authorized on the host. GCP installs Docker, Dokku, and the plugins over administrator SSH. [Installer configuration](../gcp/dokku_install.tf)

The GCP module passes the installer's Tailscale hostname to the provider through its host output. This orders the installer before app and service changes during apply.

## Decisions and rationale

1. **Keep the migration operationally familiar.** Retaining Dokku preserves application deployment and database-linking workflows while the VPS changes. The team understands and controls its PostgreSQL setup, and expected low traffic makes sharing the VM attractive compared with a separate managed database. The cost and untested co-location performance rationale is recorded in [GCP](../gcp/README.md#decisions-and-rationale).
2. **Reuse installation knowledge and expose configuration declaratively.** The installer module owns OS/package compatibility and installation ordering, avoiding a custom Dokku installer in cloud-init. The local provider override supplies needed capabilities before a registry release includes them, without changing the shared deployment workflow.
3. **Respect the provider's planning-time connection.** The Dokku provider opens SSH during planning. Exclude `module.dokku` on the first apply to install Dokku before running a full plan.
4. Dokku manages Caddy. Watchtower automatically updates GeoIP, ZIP codes, cloudflared, and itself. [VM containers](containers.md)
5. **Keep persistent identity and deployment intent stable.** Existing app/service names and state moves avoid replacing data-bearing resources during naming cleanup. Bounded Docker logs protect disk space shared with PostgreSQL and the planned registry. Forwarding the browser's HTTPS scheme through the local HTTP proxy keeps application URL and cookie behavior consistent with Cloudflare's HTTPS endpoint.
6. **Manage backups through the provider.** The local fork configures the Dokku Postgres plugin to upload a backup every day at 03:00 UTC. A private Cloudflare Worker retains the latest 30 UTC days with completed uploads under `dokku-postgres/`. [Backup setup](#database-backups)

## Local provider

The root Justfile exports an absolute `TF_CLI_CONFIG_FILE` pointing at the local `dev.tfrc`. The `~> 0.5.3` constraint in the [root provider configuration](../providers.tf) supplies a published version for initialization. The override supplies app networking, image deployment, and `dokku_postgres_backup` for plans and applies. The backup resource requires [OpenTofu 1.11 or later](https://opentofu.org/docs/v1.11/intro/whats-new/#ephemeral-resources--write-only-attributes).

1. Clone the provider fork into a directory of your choice and build the pinned commit with Go 1.23 or later.

   ```sh
   git clone https://github.com/iloveitaly/terraform-provider-dokku.git
   cd terraform-provider-dokku
   git checkout --detach 09491c5911c5fee095c012cdd235190ee57ebe96
   go build -o bin/terraform-provider-dokku .
   ```

2. From `infra/`, copy `dev.tfrc.template` to `dev.tfrc` and set the override to the absolute path of the fork's `bin` directory. Git ignores this machine-specific file.
3. Run operator commands through the `infra/Justfile` so OpenTofu picks up `dev.tfrc`. The installer-first setup below is required because the provider opens SSH and checks Dokku during planning.

Sources reviewed: the local fork's `docs/resources/app.md`, PostgreSQL/Redis service and link docs, `internal/provider/resource_app.go`, `dokku.go`, `dokku_generic_service_link.go`, and `provider.go`. Its unpublished schema takes precedence over registry documentation for development-only fields.

For installer development, use an ignored `gcp/dokku_install_override.tf` with a `module "acme_app_dokku_install"` block that sets `source` to the local checkout relative to `gcp/`. Run `just _tofu init` after adding or removing the override. The shared configuration pins the Git source in [gcp/dokku_install.tf](../gcp/dokku_install.tf). [OpenTofu override files](https://opentofu.org/docs/language/files/override/)

## Bootstrap

1. Verify the application host is reachable as `deploy@acme-app.tail000000.ts.net` and record its verified ECDSA host key under that name in `~/.ssh/known_hosts`. Configure a single identity for that target in OpenSSH and make it available through `SSH_AUTH_SOCK`. [SSH key setup](../manual-1password-setup.md#ssh-bookmarks-and-automatic-key-selection)
2. With the VM enrolled, initialize and apply from `infra/`:

   ```sh
   just _tofu init
   just apply -exclude=module.dokku
   ```

   The GCP module installs Docker Engine, Dokku 0.38.34, PostgreSQL and Redis plugins, and bounded Docker logging. Review the rest of the included root changes before applying.
3. Verify `ssh dokku@acme-app.tail000000.ts.net version` works with the authorized deployment key. The full apply configures Docker socket access and installs the tunnel token. [Container first start](containers.md#first-start)
4. For a fresh state, run `just apply -target=module.dokku.dokku_global_logs.acme_app_vector` to start Vector. Use an import block to adopt `/var/lib/dokku/data/logs/vector.json` at `module.dokku.system_file.acme_app_vector_config`. Remove the block after applying the import.
5. Review the full root plan, then apply to configure the app, databases, service links, and Vector logging:

   ```sh
   just _tofu plan
   just apply
   ```

   A normal subsequent apply uses this same root/state. GCP VM resources should not be replaced by this refactor.

## Read-only PostgreSQL login

Terraform generates the password for the **Acme Corp Postgres Read Only User** item, manages the item through the 1Password provider, and applies the same password to `acme_read_only` over administrator SSH. The item's **Connection** section includes the live Dokku container IP, concealed connection URL, and SSH username and host. Terraform state contains the password and the connection URL. The role can read existing `public` tables and future `public` tables created by `postgres`.

The first apply of this configuration rotates the password. For later rotations, use `just _tofu plan -replace=module.dokku.random_password.acme_postgres_read_only` and pass the same flag to `just apply`. Refresh any consumers that store a copy of the credential, including Retool.

The SQL runs when its Terraform resource is created or replaced. If the role is removed outside Terraform, use `just _tofu plan -replace=module.dokku.terraform_data.acme_postgres_read_only` to preview re-creation with the current password, then pass the same flag to `just apply`.

## Retool PostgreSQL tunnel

1. The tracked [Retool public key](../retool.pub) comes from the organization’s PostgreSQL resource under **Advanced Options → Enable SSH tunnel**. The firewall and SSH key both use the default Retool Cloud `us-west-2` ranges in [the root locals](../locals.tf). Update those ranges if the resource uses a different outbound region. [Retool IP allowlist](https://docs.retool.com/data-sources/reference/ip-allowlist-cloud-orgs)
2. From `infra/`, review `just _tofu plan` and run `just apply`. Confirm that the Postgres service gains a loopback binding in place and that the SSH firewall rule targets only the app VM. The local `retool` account accepts the Retool key and only allows forwarding to `127.0.0.1:5432`. SSH shell and subsystem sessions are disabled.
3. In Retool, set the bastion host to `vm_connections.acme_app.public_ip` from `just output`, and set the bastion port to `22`. Set the PostgreSQL host to `127.0.0.1`, the port to `5432`, the database to `acme_app_postgres`, and the user to `acme_read_only`. Use that role's password from 1Password. Test the connection and run a query against an application table. [Retool SSH setup](https://docs.retool.com/data-sources/guides/connections/ssh-tunnels)
4. If your Retool organization rotates its tunnel key, replace `retool.pub` with the new public key, review the plan, and apply again.

## Database backups

1. Verify the Cloudflare provider token can manage account API tokens. OpenTofu creates the bucket-scoped token and sends the S3 credentials through Dokku's write-only arguments. Replacing the managed token changes the credential version and reapplies backup authentication. [R2 backup credentials](../manual-1password-setup.md#database-backup-credentials)
2. From `infra/`, review `just _tofu plan` for changes to the bucket-scoped backup token, multipart cleanup rule, scheduled retention Worker, and Dokku schedule, then run `just apply`. The installed Postgres plugin commit `e5840e2ce85786b3ebedc06ac0c6d0b786732fb8` reports the schedule and credential fingerprints the local provider requires.
3. Verify the entry with `sudo dokku cron:list --global` on the VM. Run one backup from the VM with `sudo dokku postgres:backup acme_app_postgres myapp-database-backups/dokku-postgres` and confirm the archive appears in R2. Check `sudo dokku postgres:backup-logs acme_app_postgres` after the first scheduled run and restore an archive into a disposable Postgres service.
4. The retention Worker runs at 12:00 UTC. It skips deletion until the current UTC day has a completed archive uploaded at least one hour earlier. It keeps every matching archive from the 30 most recent UTC days with uploads. A missed day consumes no retention slot. [Retention configuration](../cloudflare/r2_bucket_database_backups.tf)

### Backup heartbeat

The Dokku `backup-heartbeat` plugin sends an HTTPS GET to Uptime Kuma after a successful upload to the configured R2 path. A manual backup to the same path also sends a heartbeat. [Plugin documentation](https://github.com/iloveitaly/dokku-backup-heartbeat)

1. The full Kuma push URL is pinned as `postgres_backup_heartbeat_url` in the root [locals](../locals.tf).
2. Set the Kuma Push monitor's heartbeat interval to cover the 24-hour backup cadence plus normal variation in upload duration. From `infra/`, review `just _tofu plan` and run `just apply`. OpenTofu passes the ephemeral URL through `remote-exec`, which feeds it to the plugin on stdin.
3. Check `sudo dokku backup-heartbeat:report postgres acme_app_postgres myapp-database-backups/dokku-postgres` on the VM. Run the manual backup described above and confirm both a new archive in R2 and a new heartbeat in Kuma. Check the next daily run for a second heartbeat.
4. To rotate the URL, update `postgres_backup_heartbeat_url` in the root locals, increment `url_version` in [postgres_backups.tf](postgres_backups.tf), and apply. To disable delivery on the VM, run `sudo dokku plugin:disable backup-heartbeat`.

## Configuration behavior

1. Terraform creates the Dokku app with its domain, then links PostgreSQL and Redis through the plugins. The links supply `DATABASE_URL` and `REDIS_URL`. The host's only PostgreSQL binding is on IPv4 loopback for SSH forwarding.
2. The Dokku app creates and joins the shared Docker network, and Compose attaches GeoIP and ZIP codes with their private aliases. Cloudflared connects to Caddy, which uses Dokku's routing labels to find the app. [VM containers](containers.md)
3. The local provider uses SSH-agent/default-key authentication without setting `ssh_cert`. Its declared tested range ends below Dokku 0.37, while this host installs 0.38.34. `fail_on_untested_version = false` retains the version warning and allows the configured version; it does not establish runtime compatibility.



Network-update rebuild errors may be treated as an undeployed app by the local provider. Verify application health after changing network settings.

The prior app, service, and installer state moves have been recorded in shared state, and the completed `moved` blocks have been removed. The app source repository is `acme-org/myapp`.
