# share Dokku networking, SSH, and lookup service configuration
locals {
  # use a private suffix for Dokku's Docker network aliases: https://dokku.com/docs/networking/network/
  acme_tld          = "internal"
  acme_network      = var.base_name
  docker_ssh_target = "${var.docker_ssh_user}@${var.ssh_host}"

  internal_service_urls = {
    geoip    = "http://geoip.web.${local.acme_tld}:${var.lookup_service_ports.geoip}/"
    zipcodes = "http://zipcodes.web.${local.acme_tld}:${var.lookup_service_ports.zipcodes}"
  }
}
