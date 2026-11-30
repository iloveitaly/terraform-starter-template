# VM containers

The [Docker provider](containers.tf) applies the [Compose project](compose.yaml.tftpl) over SSH. It pulls and starts GeoIP, ZIP codes, cloudflared, Watchtower, and Docker image cleanup, and reconciles the project when its definition changes. OpenTofu tracks the project by name.

Watchtower checks the Compose containers, including itself, daily at 04:17 UTC and replaces them individually when their image changes. Selection requires both the opt-in label and the stack scope. Dokku apps and databases retain their own deployment workflows. [Watchtower self-updates](https://watchtower.nickfedor.com/v1.24.0/getting-started/updating-watchtower/)

Docker image cleanup uses the upstream scheduler to preview removals for `myapp` daily at 04:47 UTC. It runs in dry-run mode until the cleaner can protect the source tags Dokku needs for rebuilds. Read the report with `docker logs acme-docker-image-cleanup` on the VM. [Upstream deployment](https://github.com/iloveitaly/docker-image-cleanup/tree/v0.2.0#docker)

GeoIP and ZIP codes share Dokku's `acme` Docker network. The app uses `http://geoip.web.internal:8080/` and `http://zipcodes.web.internal:8000`. Both lookup services also bind to host loopback (`127.0.0.1:8080` and `127.0.0.1:8000`) so the host-networked `cloudflared` connector can serve `geoip.example.com` and `zips.example.com` without exposing public host ports.

Cloudflare redirects browser HTTP to HTTPS and `cloudflared` uses `network_mode: host` to connect to Caddy at `127.0.0.1:80`; connecting from loopback ensures Caddy trusts `X-Forwarded-For` by default without configuring Docker bridge subnets as trusted proxies. Apply removes the old proxy from the auxiliary project, selects Caddy globally, and starts Dokku's proxy with `dokku caddy:start`. The app's Caddy labels send `X-Forwarded-Proto: https` upstream for its Cloudflare hostname. Dokku injects the labels on the next app deploy or rebuild, when domain and port changes also take effect. [Dokku Caddy routing](https://dokku.com/docs/networking/proxies/caddy/)

The Docker installer installs Compose through the `docker-ce-cli` APT recommendation. During apply, OpenTofu grants the administrator Docker socket access. The system provider manages the root-owned `0700` directory and installs the Cloudflare token at `/etc/acme/tunnel-token` before the auxiliary Compose project starts. The file uses mode `0400` and UID/GID `65532:65532`. The provider redacts the token in output and stores it in state. An apply that updates the file restarts a running connector. [System file resource](https://github.com/neuspaces/terraform-provider-system/blob/v0.5.0/docs/resources/file.md)

## First start

1. Follow [Dokku bootstrap](README.md#bootstrap) through the apply that excludes `module.dokku`.
2. Run `just _tofu init` to resolve the providers. Review the [one-time token file adoption](#adopt-the-existing-token-file) before applying. If containers were previously started outside Compose, use [the handoff steps](#existing-stack-handoff) for this apply. Once the app is deployed, verify both lookups and the public HTTPS endpoint.

## Adopt the existing token file

OpenTofu reads the VM's ECDSA host key from `~/.ssh/known_hosts` and passes it to the system provider and SSH provisioners for verification. The [root import blocks](../modules.tf) adopt the existing VM's directory and token file during the next apply. Review the plan for two imports. After adoption, remove those blocks so a fresh deployment can create both paths.

## Existing stack handoff

1. Review the plan. If OpenTofu tracked the old Docker containers or images, the plan should release them from state while preserving them on the host.
2. Before applying, stop the previous Watchtower container if present and rename each old stack container by appending `-previous`. Leave the old lookup and tunnel containers running during the switch so they can keep serving requests.
3. Apply the plan to start the Compose stack. Verify the new lookup and connector containers, then remove the renamed containers.
