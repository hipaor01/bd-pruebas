output "name" {
  description = "Nombre de la VM."
  value       = google_compute_instance.this.name
}

output "instance_id" {
  description = "ID de la instancia."
  value       = google_compute_instance.this.instance_id
}

output "self_link" {
  description = "Self link de la instancia."
  value       = google_compute_instance.this.self_link
}

output "internal_ip" {
  description = "IP interna fija de la VM (la que usan los clientes a través del peering)."
  value       = google_compute_address.internal.address
}

output "service_account_email" {
  description = "Email de la service account de la VM."
  value       = google_service_account.this.email
}
