# TODO WIP
# https://github.com/psviderski/unregistry/issues/32

# - PORT=5000 when using dokku. This is what the health check expects

DOKKU_APP := "acme-app"
DOKKU_POSTGRES_SERVICE := "acme_app_postgres"

DOKKU_APP_OPTION := "--app " + DOKKU_APP

DOKKU_SERVER_HOST := "acme-app.tail000000.ts.net"
DOKKU_SSH_TARGET := "deploy@" + DOKKU_SERVER_HOST

# the `dokku` cli only traces its own output if DOKKU_TRACE is set
# detect if it's set and make sure --trace is passed to the cli to trace remote commands too
DOKKU_TRACE_OPTION := if env_var_or_default("DOKKU_TRACE", "0") == "1" { "--trace" } else { "" }

# require the agent detector before running dokku commands
@_deny_agents:
    command -v is-ai-agent >/dev/null || { echo "error: is-ai-agent is required" >&2; exit 1; }
    if is-ai-agent; then echo "error: AI should never run dokku" >&2; exit 1; fi

# https://github.com/psviderski/unregistry
# install `docker pussh` on the local machine
setup_dokku_unregistry: _deny_agents _dev_only
    mkdir -p ~/.docker/cli-plugins
    curl -sSL https://raw.githubusercontent.com/psviderski/unregistry/main/docker-pussh \
        -o ~/.docker/cli-plugins/docker-pussh
    chmod +x ~/.docker/cli-plugins/docker-pussh

# setup a dokku remote
setup_dokku_remote: _deny_agents _dev_only
    if ! git remote | grep -q dokku; then \
        git remote add dokku dokku@{{DOKKU_SERVER_HOST}}:{{DOKKU_APP}}; \
    fi

    # TODO on non-macos machines, we could just install the script as a binary file, but we'll leave this until later
    # right now, we can't install this via mise
    brew install dokku/repo/dokku

setup_dokku: _deny_agents setup_dokku_unregistry setup_dokku_remote

# UNREGISTRY_DEBUG=1
# ghcr.io/acme-org/myapp-web:latest
build_pussh $UNREGISTRY_IMAGE="ghcr.io/psviderski/unregistry:0.4.2": _deny_agents
    docker tag {{PYTHON_IMAGE_TAG}} {{PYTHON_PRODUCTION_IMAGE_NAME}}:{{GIT_SHA}}
    docker pussh {{PYTHON_PRODUCTION_IMAGE_NAME}}:{{GIT_SHA}} {{DOKKU_SSH_TARGET}}

    docker tag {{PYTHON_IMAGE_TAG}} {{PYTHON_PRODUCTION_IMAGE_NAME}}:latest
    docker pussh {{PYTHON_PRODUCTION_IMAGE_NAME}}:latest {{DOKKU_SSH_TARGET}}

deploy: _deny_agents && _sentry_notify_deploy
    # TODO dokku failures do not report a non-zero exit code

    # env must be passed as arguments, not via stdin
    # we avoid a restart since the from-image will restart the app
    # note that variables are NOT unset when this is run, so we need to unset thpem manually
    DOKKU_HOST={{DOKKU_SERVER_HOST}} dokku {{DOKKU_APP_OPTION}} config:set --encoded --no-restart \
        $(just direnv_export_docker "env/production.backend.sh" --dokku)

    DOKKU_HOST={{DOKKU_SERVER_HOST}} dokku {{DOKKU_APP_OPTION}} {{DOKKU_TRACE_OPTION}} git:from-image {{PYTHON_PRODUCTION_IMAGE_NAME}}:{{GIT_SHA}}

    # the image is complicated to build,
    # git push dokku main

# register the deployed commit on both Sentry projects, attach commits, and record the deploy
[script]
_sentry_notify_deploy: _deny_agents
    # local dev shells don't load production vars; pull SENTRY_AUTH_TOKEN, SENTRY_ORG, and project slugs
    eval "$(just direnv_export_docker "env/production.sentry.sh" --shell)"

    # passing -p to set-commits creates/updates the release with both projects before attaching commits
    sentry-cli releases set-commits -p "$SENTRY_FRONTEND_PROJECT" -p "$SENTRY_BACKEND_PROJECT" "{{GIT_SHA}}" --auto --ignore-missing
    sentry-cli releases finalize "{{GIT_SHA}}"
    sentry-cli deploys new --release "{{GIT_SHA}}" -e production

# TODO would be better to assign DOKKU_HOST on the recipe-level https://github.com/casey/just/issues/2825
[positional-arguments]
dokku *args: _deny_agents
    DOKKU_HOST={{DOKKU_SERVER_HOST}} dokku {{DOKKU_APP_OPTION}} {{DOKKU_TRACE_OPTION}} "$@"

# TODO pull the port config stuff from the other infra config stuff
# dokku letsencrypt:set myapp email admin@example.com
# dokku letsencrypt:enable myapp

dokku_production_version: _deny_agents
    DOKKU_HOST={{DOKKU_SERVER_HOST}} dokku {{DOKKU_APP_OPTION}} run 'echo $BUILD_COMMIT'

[script]
dokku_dump_production: _deny_agents _dev_only
    export DOKKU_HOST={{DOKKU_SERVER_HOST}}

    mkdir -p $TMP_DIRECTORY/database-backups
    local dump_file="$TMP_DIRECTORY/database-backups/$(date +%Y-%m-%d)_production.dump"

    dokku {{DOKKU_APP_OPTION}} {{DOKKU_TRACE_OPTION}} postgres:export {{DOKKU_POSTGRES_SERVICE}} > "$dump_file"

    echo "{{BLUE}}Created file: $dump_file{{NORMAL}}"
    echo "Example restore: \n{{ BLUE }}docker compose run --volume \"$(pwd)/tmp/database-backups:/tmp/database-backups\" postgres pg_restore --no-owner --no-privileges --if-exists --clean -d \$DATABASE_URL /$dump_file{{ NORMAL }}"
    echo "Example migration: \n{{ BLUE }}python migrations/sanitize_production.py{{ NORMAL }}"

[script]
dokku_import_production_database: _deny_agents dokku_dump_production db_reset_schema
    # Find the most recent dump file
    local dump_file=$(ls -t $TMP_DIRECTORY/database-backups/*.dump | head -n 1)

    echo "{{BLUE}}Importing database from: $dump_file{{NORMAL}}"

    docker compose run --volume "$(pwd)/tmp/database-backups:/tmp/database-backups" postgres pg_restore --no-owner --no-privileges --if-exists --clean -d $DATABASE_URL "$dump_file"

    # migration production requires correct database state
    just db_migrate

    just _banner_echo "Running production migration script"
    uv run python migrations/sanitize_production.py

# open a interactive shell on the production machine
dokku_shell: _deny_agents
    just dokku run

# db_repl:
# docker exec -it dokku.postgres.acme_app_postgres psql -U postgres
