output "network_name" {
  description = "Nombre de la VPC."
  value       = module.vpc_network.network_name
}

output "network_self_link" {
  description = "Self link de la VPC; úsalo como peer_network al crear el peering en el otro proyecto."
  value       = module.vpc_network.network_self_link
}

output "subnet_id" {
  description = "ID de la subred donde desplegar la e2-micro."
  value       = module.vpc_network.subnet_id
}

output "network_tag" {
  description = "Tag de red que debe llevar la VM para que apliquen las reglas de firewall."
  value       = module.vpc_network.network_tag
}

output "postgres_internal_ip" {
  description = "IP interna de PostgreSQL: es la que usan los clientes de los proyectos con peering."
  value       = module.postgres_vm.internal_ip
}

output "postgres_vm_name" {
  description = "Nombre de la VM de PostgreSQL (para gcloud compute ssh --tunnel-through-iap)."
  value       = module.postgres_vm.name
}
