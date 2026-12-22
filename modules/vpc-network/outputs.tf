output "network_name" {
  description = "Nombre de la VPC."
  value       = google_compute_network.this.name
}

output "network_id" {
  description = "ID de la VPC (projects/<p>/global/networks/<n>)."
  value       = google_compute_network.this.id
}

output "network_self_link" {
  description = "Self link de la VPC; es lo que el otro extremo del peering usa como peer_network."
  value       = google_compute_network.this.self_link
}

output "subnet_name" {
  description = "Nombre de la subred."
  value       = google_compute_subnetwork.this.name
}

output "subnet_id" {
  description = "ID de la subred."
  value       = google_compute_subnetwork.this.id
}

output "network_tag" {
  description = "Network tag que debe llevar la VM para que apliquen las reglas de firewall."
  value       = var.postgres_target_tag
}
