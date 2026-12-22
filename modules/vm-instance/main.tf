# Service account dedicada (evita usar la default de Compute, que tiene rol Editor).
resource "google_service_account" "this" {
  project      = var.project_id
  account_id   = coalesce(var.service_account_id, var.name)
  display_name = "SA de la VM ${var.name}"
}

resource "google_project_iam_member" "sa_roles" {
  for_each = toset(var.service_account_roles)

  project = var.project_id
  role    = each.value
  member  = "serviceAccount:${google_service_account.this.email}"
}

# IP interna fija: los otros proyectos (peering) apuntan a ella, así que no debe cambiar.
resource "google_compute_address" "internal" {
  project      = var.project_id
  region       = var.region
  name         = "${var.name}-internal"
  subnetwork   = var.subnet_id
  address_type = "INTERNAL"
  address      = var.internal_ip
}

# Disco de datos separado del de arranque: permite recrear la VM sin perder datos.
resource "google_compute_disk" "data" {
  count = var.data_disk_size_gb > 0 ? 1 : 0

  project = var.project_id
  zone    = var.zone
  name    = "${var.name}-data"
  type    = var.data_disk_type
  size    = var.data_disk_size_gb
  labels  = var.labels
}

resource "google_compute_instance" "this" {
  project      = var.project_id
  zone         = var.zone
  name         = var.name
  machine_type = var.machine_type
  tags         = var.tags
  labels       = var.labels

  # El script va en el metadato "startup-script" y no en metadata_startup_script: este último
  # fuerza el reemplazo de la VM en cada cambio, el metadato se actualiza en caliente.
  metadata = merge(
    var.metadata,
    { enable-oslogin = "TRUE" },
    var.startup_script == null ? {} : { startup-script = var.startup_script },
  )

  boot_disk {
    initialize_params {
      image  = var.image
      size   = var.boot_disk_size_gb
      type   = var.boot_disk_type
      labels = var.labels
    }
  }

  dynamic "attached_disk" {
    for_each = google_compute_disk.data
    content {
      source      = attached_disk.value.id
      device_name = "data"
    }
  }

  network_interface {
    subnetwork = var.subnet_id
    network_ip = google_compute_address.internal.address

    # Solo se asigna IP pública si se pide; por defecto sale por Cloud NAT.
    dynamic "access_config" {
      for_each = var.assign_public_ip ? [1] : []
      content {}
    }
  }

  service_account {
    email  = google_service_account.this.email
    scopes = ["cloud-platform"] # los permisos reales los limitan los roles IAM de la SA
  }

  shielded_instance_config {
    enable_secure_boot          = true
    enable_vtpm                 = true
    enable_integrity_monitoring = true
  }

  allow_stopping_for_update = true
}
