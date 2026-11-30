# AGENTS.md

## Repository Goal

This repository extracts working Terraform / OpenTofu (and closely related infrastructure) configurations from real projects, anonymizes them, and keeps them around as working example code and starter templates.

## Guidelines

### 1. Directory Naming
- Name every extracted snapshot directory `YYYY-MM-DD-<keywords>` using **up to five lowercase, hyphen-separated keywords** describing its contents (e.g. `2026-03-23-cloudflare-resend-google-workspace-dokku`, `2026-11-29-gcp-tailscale-dokku-cloudflare-posthog`).
- Update `README.md` with a summary and links whenever a new snapshot directory is added or renamed.

### 2. Keep Examples Working & Realistic
- Preserve real, tested resource configurations, provider version constraints, variable structures, and wiring patterns.
- Keep technical comments that explain non-obvious provider quirks, ordering dependencies, or operational steps—just anonymize any project-specific names inside them.
- Avoid refactoring working patterns into speculative abstractions unless asked; the primary value is proven, working code.

### 3. Strict Anonymization (Zero Trace of Original Projects)
**No secrets, special IDs, or names from the original project may stay around anywhere in the repository**—including file contents, filenames, comments, markdown docs, `Justfile`s, `.gitignore` entries, and helper scripts.

Before committing or finalizing any extracted configuration:

- **Delete sensitive/generated files**:
  - State files: `*.tfstate`, `*.tfstate.*`
  - Credential & auth files: GCP/cloud service account JSONs, impersonation configs, keys, `.env` / `.envrc` with real values
  - Local artifacts: `.terraform/`, `.DS_Store`
- **Scrub every identifying value across all files and filenames**:
  - **Secrets & credentials**: API keys, tokens, passwords, private keys, service account emails, OAuth client IDs, and secret paths/vault references.
  - **Special IDs**: Cloud project IDs, account IDs, zone IDs, tunnel IDs, resource UUIDs, 1Password vault/item UIDs, and any other provider- or org-specific identifiers.
  - **Names**: Project, company, product, app, service, server/host, SSH user, database, group, and person names—replace with generic placeholders (`myapp`, `acme`, `app_postgres`, `deploy`, `alice`, `bob`).
  - **Domains & emails**: Use RFC 2606 domains (`example.com`, `api.example.com`) and generic addresses (`alice@example.com`, `admin@example.com`).
  - **IP addresses**: Use RFC 5737 documentation ranges (`192.0.2.x`, `198.51.100.x`, `203.0.113.x`).
- **Audit before finishing**: Search the extracted directory for any leftover original project names, personal names, domains, emails, IPs, or IDs (including inside comments and `.gitignore` files) to confirm nothing slipped through.

### 4. Safety Rules
- Never run `terraform` or `tofu` commands that touch remote state or real infrastructure (`plan`, `apply`, `destroy`, `import`, `output`).
- Never leave real credentials, tokens, or state files tracked in git.
- When verifying anonymized configs, prefer static checks (e.g. searching for leftover domains, emails, IPs, and project names; formatting with `tofu fmt` / `terraform fmt`).
