#!/usr/bin/env bash
# Description: install the Hermes CLIs and serve both dashboards on the tailnet
set -euo pipefail

INTERNAL_USER="${hermes_internal_username}"
EXTERNAL_USER="${hermes_external_username}"
INTERNAL_PORT=9119
EXTERNAL_PORT=9121
INTERNAL_PREFIX="${hermes_internal_prefix}"
EXTERNAL_PREFIX="${hermes_external_prefix}"
LOOPBACK="127.0.0.1"
HERMES_INSTALLER_URL="https://hermes-agent.nousresearch.com/install.sh"

TAILSCALE_HOST=$(tailscale status --json | python3 -c 'import json, sys; name = json.load(sys.stdin)["Self"]["DNSName"].rstrip("."); assert name; print(name)')

# first boot and the SSH provisioner can both reach this script after Tailscale enrolls
exec 9>"${hermes_install_lock_path}"
flock 9

configure_dashboard() {
    local user=$1 port=$2 prefix=$3 uid

    # run as the non-sudo service user in a clean login environment so HOME and launcher paths belong to it
    runuser -l "$user" -c "bash -s -- '$port' 'https://$TAILSCALE_HOST$prefix' '$HERMES_INSTALLER_URL' '$LOOPBACK' '$prefix'" <<'USER_SETUP'
set -euo pipefail
umask 077

PORT=$1
PUBLIC_URL=$2
INSTALLER_URL=$3
LOOPBACK=$4
PREFIX=$5
HERMES_BIN="$HOME/.local/bin/hermes"
UNIT_PATH="$HOME/.config/systemd/user/hermes-dashboard.service"
AUTH_PATH="$HOME/${hermes_dashboard_auth_relative_path}"
PATCH_PATH="$HOME/.hermes/tailscale-dashboard-prefix.py"

if [[ ! -x "$HERMES_BIN" ]]; then
    curl -fsSL "$INSTALLER_URL" | bash -s -- --non-interactive
    test -x "$HERMES_BIN"
fi

install -d "$UNIT_PATH.d"
if [[ ! -f "$UNIT_PATH" ]]; then
    if [[ ! -s "$AUTH_PATH" ]]; then
        PASSWORD_HASHER=$(cat <<'PASSWORD_HASHER_SOURCE'
${hermes_dashboard_password_hasher}
PASSWORD_HASHER_SOURCE
)
        PASSWORD_HASH=$(printf '{}\n' | python3 -c "$PASSWORD_HASHER")
        SECRET=$(openssl rand -hex 32)
        printf 'HERMES_DASHBOARD_BASIC_AUTH_USERNAME=%s\nHERMES_DASHBOARD_BASIC_AUTH_PASSWORD_HASH=%s\nHERMES_DASHBOARD_BASIC_AUTH_SECRET=%s\n' \
            "$USER" "$PASSWORD_HASH" "$SECRET" > "$AUTH_PATH"
    fi

    cat > "$UNIT_PATH" <<UNIT
[Unit]
Description=Hermes Agent dashboard

[Service]
WorkingDirectory=%h/.hermes
ExecStart=$HERMES_BIN dashboard --host $LOOPBACK --port $PORT --no-open
Restart=on-failure
RestartSec=5s

[Install]
WantedBy=default.target
UNIT
fi

# Serve strips its mount prefix and sends no X-Forwarded-Prefix, which Hermes uses for assets and cookie paths
# https://github.com/NousResearch/hermes-agent/issues/91658
cat > "$PATCH_PATH" <<'PYTHON'
from pathlib import Path

HERMES_SOURCE_DIR = Path.home() / ".hermes/hermes-agent/hermes_cli"
PREFIX_LOOKUP = 'request.headers.get("x-forwarded-prefix")'
CONFIGURED_PREFIX_LOOKUP = f'(os.environ.get("HERMES_TAILSCALE_DASHBOARD_PREFIX") or {PREFIX_LOOKUP})'
PREFIX_LOOKUP_COUNTS = {"dashboard_auth/prefix.py": 1, "web_server_dashboard.py": 2}

updated_sources = {}
for filename, expected_count in PREFIX_LOOKUP_COUNTS.items():
    source_path = HERMES_SOURCE_DIR / filename
    source = source_path.read_text()
    patched_count = source.count(CONFIGURED_PREFIX_LOOKUP)
    if patched_count == expected_count:
        continue

    assert patched_count == 0 and source.count(PREFIX_LOOKUP) == expected_count, (
        f"Hermes changed its dashboard prefix lookup in {source_path}"
    )
    updated_sources[source_path] = source.replace(PREFIX_LOOKUP, CONFIGURED_PREFIX_LOOKUP)

for source_path, source in updated_sources.items():
    staged_path = source_path.with_suffix(".py.new")
    staged_path.write_text(source)
    staged_path.chmod(source_path.stat().st_mode & 0o777)
    staged_path.replace(source_path)
PYTHON

# keep any existing dashboard unit and apply its managed authentication through the drop-in
cat > "$UNIT_PATH.d/tailscale.conf" <<DROP_IN
[Service]
EnvironmentFile=-$AUTH_PATH
UnsetEnvironment=HERMES_DASHBOARD_BASIC_AUTH_PASSWORD
Environment=HERMES_DASHBOARD_PUBLIC_URL=$PUBLIC_URL
Environment=HERMES_TAILSCALE_DASHBOARD_PREFIX=$PREFIX
ExecStartPre=/usr/bin/python3 $PATCH_PATH
DROP_IN
USER_SETUP

    # allow user systemd services (such as hermes gateway) to survive logout and start on boot
    uid=$(id -u "$user")
    loginctl enable-linger "$user"
    systemctl start "user@$uid.service"
    runuser -u "$user" -- env "XDG_RUNTIME_DIR=/run/user/$uid" systemctl --user daemon-reload
    runuser -u "$user" -- env "XDG_RUNTIME_DIR=/run/user/$uid" systemctl --user enable hermes-dashboard.service
    runuser -u "$user" -- env "XDG_RUNTIME_DIR=/run/user/$uid" systemctl --user restart hermes-dashboard.service
}

assert_dashboard_ready() {
    local url=$1 prefix=$2 status redirect

    status=$(curl -fsS --retry 8 --retry-all-errors --max-time 10 \
        -H "Host: $TAILSCALE_HOST" -H "X-Forwarded-Proto: https" "$url/api/status")
    python3 -c 'import json, sys; assert json.load(sys.stdin)["auth_required"] is True' <<< "$status"

    # a healthy API alone does not prove Hermes generates login URLs under the mount
    redirect=$(curl -fsS --max-time 10 -o /dev/null -w '%header{location}' \
        -H "Host: $TAILSCALE_HOST" -H "X-Forwarded-Proto: https" "$url/")
    [[ "$redirect" == "$prefix/login?"* ]]
}

configure_dashboard "$EXTERNAL_USER" "$EXTERNAL_PORT" "$EXTERNAL_PREFIX"
configure_dashboard "$INTERNAL_USER" "$INTERNAL_PORT" "$INTERNAL_PREFIX"

internal_url="http://$LOOPBACK:$INTERNAL_PORT"
external_url="http://$LOOPBACK:$EXTERNAL_PORT"
assert_dashboard_ready "$internal_url" "$INTERNAL_PREFIX"
assert_dashboard_ready "$external_url" "$EXTERNAL_PREFIX"

# expose the loopback-only web dashboards on the tailnet; tailscaled persists serve config across reboots
tailscale serve --bg --https=443 --set-path="$INTERNAL_PREFIX" "$internal_url"
tailscale serve --bg --https=443 --set-path="$EXTERNAL_PREFIX" "$external_url"
assert_dashboard_ready "https://$TAILSCALE_HOST$INTERNAL_PREFIX" "$INTERNAL_PREFIX"
assert_dashboard_ready "https://$TAILSCALE_HOST$EXTERNAL_PREFIX" "$EXTERNAL_PREFIX"

serve_config=$(tailscale serve status --json)
legacy_target=$(python3 -c 'import json, sys; print((json.load(sys.stdin) or {}).get("Web", {}).get(sys.argv[1], {}).get("Handlers", {}).get("/", {}).get("Proxy", ""))' "$TAILSCALE_HOST:443" <<< "$serve_config")
if [[ "$legacy_target" == "$internal_url" ]]; then
    tailscale serve --bg --https=443 --set-path=/ off
fi
