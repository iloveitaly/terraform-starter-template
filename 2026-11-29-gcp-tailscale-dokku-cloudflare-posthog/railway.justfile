# feature requests:
# https://discord.com/channels/713503345364697088/1468013130696233044
# https://discord.com/channels/713503345364697088/1468026150440669204
# https://discord.com/channels/713503345364697088/1468010892992974858
# https://discord.com/channels/713503345364697088/1468011203648426166
# https://discord.com/channels/713503345364697088/1468259653434478744
# https://discord.com/channels/713503345364697088/1465745933760200736
# https://discord.com/channels/713503345364697088/1471224666042400897
#
# reported issues:
# - https://github.com/railwayapp/cli/issues/1105
# - https://github.com/railwayapp/cli/issues/1104
#
# notes:
# - could not figure out how to initiate a deploy from the cli
# - this approach doesn't work since we need an account-level token in order to create new services: RAILWAY_PROJECT_ID=$(railway status --json | jq -r '.id')
#
# TODO integrate this into a script
# - Create RAILWAY_API_TOKEN at https://railway.com/account/tokens with Workspace set to "No workspace".
#   The preview script requires an account-level token for its `me { workspaces }` query;
#   selecting a workspace creates a workspace-scoped token that cannot run that query.
# item "Railway" in vault "Personal"
# "op://railwayvaultuuid0000000000/railwayitemuuid00000000000/acme-preview-environments-token"
# https://railway.com/account/tokens => "Acme Corp Preview Environments"
#  {"error": "Railway API error during meWorkspaces: Not Authorized\n  Hint: Check that RAILWAY_API_TOKEN is a Railway Account/Personal API token with access to this workspace/project.\n  Project Tokens only have access to a single project/environment and cannot create/delete services or list workspace projects."}
# gh secret set RAILWAY_API_TOKEN --app actions --body "$RAILWAY_API_TOKEN"

# Create the services necessary to set up future preview environments
railway_create_services:
    railway add --database redis --service myapp-preview-redis
    railway add --database postgres --service myapp-preview-postgres

    # TODO this shouldn't really be here and should be configured somewhere else...
    railway add --repo acme-org/myapp-crm-integration --service staging-crm --variables PYTHON_ENV=staging --verbose

railway_postgres_open:
    # open $(railway vars list --service Postgres --json | jq -r '.DATABASE_PUBLIC_URL')
    open "$RAILWAY_PREVIEW_DATABASE_URL"

railway_redis_open:
    # open $(railway vars list --service Redis --json | jq -r '.REDIS_PUBLIC_URL')
    open "$RAILWAY_PREVIEW_REDIS_URL"

# railway account can have multiple projects

RAILWAY_PREVIEW_ENVIRONMENTS_PROJECT_NAME := "myapp-preview-environments"

# project can have multiple environments

RAILWAY_PREVIEW_ENVIRONMENTS_ENVIRONMENT_NAME := "production"

[script]
railway_create_preview_environment branch_name:
    just _banner_echo "Creating Preview Environment for branch '{{ branch_name }}'"

    # collect the output to grab the created service name and IDs so we can configure environment variables
    output=$(uv run --script playground/railway_release_preview.py create --branch "{{ branch_name }}" --project-name "{{ RAILWAY_PREVIEW_ENVIRONMENTS_PROJECT_NAME }}" --json)
    echo "$output"
    service_name=$(echo "$output" | jq -r '.service_name')
    service_id=$(echo "$output" | jq -r '.service_id')
    project_id=$(echo "$output" | jq -r '.project_id')
    environment_id=$(echo "$output" | jq -r '.environment_id')
    database_url=$(echo "$output" | jq -r '.database_url')
    redis_url=$(echo "$output" | jq -r '.redis_url')
    preview_url=$(echo "$output" | jq -r '.preview_url')
    preview_domain=$(echo "$preview_url" | sed -e 's|^https://||' -e 's|/$||')

    just railway_update_preview_environment {{ quote(branch_name) }}

    # the container must be running before
    uv run --script playground/railway_release_preview.py wait --branch "{{ branch_name }}" --project-name "{{ RAILWAY_PREVIEW_ENVIRONMENTS_PROJECT_NAME }}" --service "$service_name"

    seed_output=$(PYTHON_ENV="preview" BUILD_COMMIT="${GITHUB_SHA:-preview}" PYTHON_SERVER_HOST="$preview_domain" BASE_URL="https://$preview_domain/" DATABASE_URL="$database_url" REDIS_URL="$redis_url" uv run --with polyfactory --script migrations/seed.py --json)
    echo "$seed_output"

    uv run --script playground/github_pr_preview_section.py --branch "{{ branch_name }}" <<< "$seed_output"

# update variables on an existing preview service
[script]
railway_update_preview_environment branch_name:
    just _banner_echo "Updating preview environment variables"

    SERVICE_NAME=$(uv run --script playground/railway_release_preview.py get-service-name --branch {{ quote(branch_name) }})

    # split on newlines so values that contain spaces stay a single argument
    VARIABLES=(
        "${(@f)$(just direnv_export_docker env/all.sh --railway-secrets)}"
        "${(@f)$(just direnv_export_docker env/preview.sh --railway-secrets)}"
    )

    uv run --script playground/railway_release_preview.py set-variables \
        --service "$SERVICE_NAME" \
        --project-name "{{ RAILWAY_PREVIEW_ENVIRONMENTS_PROJECT_NAME }}" \
        --environment-name "{{ RAILWAY_PREVIEW_ENVIRONMENTS_ENVIRONMENT_NAME }}" \
        "${VARIABLES[@]}"

railway_cleanup_preview_environments:
    uv run --script playground/railway_release_preview.py cleanup \
        --project-name "{{ RAILWAY_PREVIEW_ENVIRONMENTS_PROJECT_NAME }}" \
        --environment-name "{{ RAILWAY_PREVIEW_ENVIRONMENTS_ENVIRONMENT_NAME }}"

# long-lived staging app inside the preview project; there is no Railway environment named staging

RAILWAY_STAGING_WEB_SERVICE := "staging-myapp"
RAILWAY_STAGING_WORKER_SERVICE := "staging-myapp-worker"

# push env/all.sh + env/preview.sh onto the staging web service and worker

# DATABASE_URL, REDIS_URL, and PYTHON_SERVER_HOST are not in those files, so each service keeps its own wiring
[script]
railway_update_staging_environment:
    just _banner_echo "Updating staging environment variables"

    # split on newlines so values that contain spaces stay a single argument
    variables=(
        "${(@f)$(just direnv_export_docker env/all.sh --railway-secrets)}"
        "${(@f)$(just direnv_export_docker env/preview.sh --railway-secrets)}"
    )

    for service in "{{ RAILWAY_STAGING_WEB_SERVICE }}" "{{ RAILWAY_STAGING_WORKER_SERVICE }}"; do
        uv run --script playground/railway_release_preview.py set-variables \
            --service "$service" \
            --project-name "{{ RAILWAY_PREVIEW_ENVIRONMENTS_PROJECT_NAME }}" \
            --environment-name "{{ RAILWAY_PREVIEW_ENVIRONMENTS_ENVIRONMENT_NAME }}" \
            "${variables[@]}"
    done
