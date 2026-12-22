# Habilita la API de Compute (necesaria para redes, subredes y peerings)
resource "google_project_service" "compute" {
  project            = var.project_id
  service            = "compute.googleapis.com"
  disable_on_destroy = false
}

# VPC custom: sin subredes automáticas, para controlar los rangos y evitar
# solapes con las redes con las que se hace peering.
resource "google_compute_network" "this" {
  project                 = var.project_id
  name                    = var.name
  auto_create_subnetworks = false

  depends_on = [google_project_service.compute]
}

resource "google_compute_subnetwork" "this" {
  project                  = var.project_id
  region                   = var.region
  name                     = var.subnet_name
  network                  = google_compute_network.this.id
  ip_cidr_range            = var.subnet_cidr
  private_ip_google_access = true
}

# Un peering por red remota. Queda INACTIVE hasta que el otro lado cree el suyo
# apuntando a esta VPC (el peering es bidireccional y se crea en cada extremo).
resource "google_compute_network_peering" "this" {
  for_each = var.peerings

  name                 = each.key
  network              = google_compute_network.this.id
  peer_network         = each.value.peer_network
  export_custom_routes = each.value.export_custom_routes
  import_custom_routes = each.value.import_custom_routes
}

# Cloud NAT: salida a internet (apt, etc.) para VMs sin IP pública.
resource "google_compute_router" "this" {
  project = var.project_id
  region  = var.region
  name    = "${var.name}-router"
  network = google_compute_network.this.id
}

resource "google_compute_router_nat" "this" {
  project                            = var.project_id
  region                             = var.region
  name                               = "${var.name}-nat"
  router                             = google_compute_router.this.name
  nat_ip_allocate_option             = "AUTO_ONLY"
  source_subnetwork_ip_ranges_to_nat = "ALL_SUBNETWORKS_ALL_IP_RANGES"

  log_config {
    enable = true
    filter = "ERRORS_ONLY"
  }
}

# PostgreSQL: solo desde los rangos indicados (p. ej. CIDRs de las VPCs con peering)
# y solo hacia las VMs con el tag de var.postgres_target_tag.
# Si la lista está vacía no se crea la regla.
resource "google_compute_firewall" "postgres" {
  count = length(var.postgres_source_ranges) > 0 ? 1 : 0

  project       = var.project_id
  name          = "${var.name}-allow-postgres"
  network       = google_compute_network.this.name
  direction     = "INGRESS"
  source_ranges = var.postgres_source_ranges
  target_tags   = [var.postgres_target_tag]

  allow {
    protocol = "tcp"
    ports    = ["5432"]
  }
}

# SSH solo a través de IAP (rango fijo de Google), sin exponer el puerto a internet.
resource "google_compute_firewall" "iap_ssh" {
  count = var.enable_iap_ssh ? 1 : 0

  project       = var.project_id
  name          = "${var.name}-allow-iap-ssh"
  network       = google_compute_network.this.name
  direction     = "INGRESS"
  source_ranges = ["35.235.240.0/20"]
  target_tags   = [var.postgres_target_tag]

  allow {
    protocol = "tcp"
    ports    = ["22"]
  }
}
