# configure the Dokku app and its PostgreSQL and Redis services
#
# - the services share the VM and persist their data on its retained boot disk
# - Dokku app and service names identify persistent workloads independently of Terraform addresses

resource "dokku_app" "acme_app" {
  # Dokku app names reject underscores: https://dokku.com/docs/appendices/0.22.0-migration-guide/
  name = "acme-app"

  domains = [var.production_app_hostname]

  # TODO It seems as though when configuration variables change, the container restart could fail and we aren't notified of this during the TOFU apply.
  config_vars = {
    GEOIP_BASE_URL = local.internal_service_urls.geoip
    # TODO We should make these ENV var names consistent
    ZIPS_API_BASE = local.internal_service_urls.zipcodes
  }

  networks {
    attach_post_create = local.acme_network
    tld                = local.acme_tld
  }
}

# bind PostgreSQL to loopback for SSH tunnels
resource "dokku_postgres_service" "acme_app_postgres" {
  name  = "acme_app_postgres"
  image = "postgres"
  # changing the PostgreSQL major version requires migrating the retained data directory
  image_version = "18.7"
  expose_on     = local.retool_postgres_address
}

# Link the services to the app...
# the link supplies DATABASE_URL using the plugin-managed database credentials
resource "dokku_postgres_service_link" "acme_app_postgres" {
  app     = dokku_app.acme_app.name
  service = dokku_postgres_service.acme_app_postgres.name

  # alias = "DATABASE_URL"
  # query_string = ""
}

# dokku logs:vector-start
#

# # dokku postgres:backup-auth acme_app_postgres KEY SECRET global s3v4 https://gateway.storjshare.io
# # 5th of every month
# # dokku postgres:backup-schedule acme_app_postgres "0 0 5 * *" ops-host-db

resource "dokku_redis_service" "acme_app_redis" {
  name          = "acme_app_redis"
  image         = "redis"
  image_version = "8.10"
}

# the link supplies REDIS_URL for the Celery broker, results, and scheduler
resource "dokku_redis_service_link" "acme_app_redis" {
  app     = dokku_app.acme_app.name
  service = dokku_redis_service.acme_app_redis.name
}
