variable "project_id" {
  description = "ID del proyecto de GCP donde se crea la VPC."
  type        = string
}

variable "region" {
  description = "Región de la subred."
  type        = string
}

variable "name" {
  description = "Nombre de la VPC."
  type        = string
}

variable "subnet_name" {
  description = "Nombre de la subred."
  type        = string
}

variable "subnet_cidr" {
  description = "Rango CIDR de la subred. No debe solapar con el de las redes con las que se hace peering."
  type        = string

  validation {
    condition     = can(cidrhost(var.subnet_cidr, 0))
    error_message = "subnet_cidr debe ser un CIDR válido (p. ej. 10.10.0.0/24)."
  }
}

variable "peerings" {
  description = <<-EOT
    Peerings con otras VPCs: nombre del peering => { peer_network, ... }.
    peer_network es la ruta de la red remota (projects/<proyecto>/global/networks/<red>).
    Hay que crear también el peering en el otro extremo para que pase a ACTIVE.
  EOT
  type = map(object({
    peer_network         = string
    export_custom_routes = optional(bool, false)
    import_custom_routes = optional(bool, false)
  }))
  default = {}
}

variable "postgres_source_ranges" {
  description = "CIDRs autorizados a conectar al puerto 5432 (p. ej. subredes de las VPCs con peering). Vacío = no se crea la regla."
  type        = list(string)
  default     = []
}

variable "postgres_target_tag" {
  description = "Network tag que deben llevar las VMs a las que aplican las reglas de firewall."
  type        = string
  default     = "postgres"
}

variable "enable_iap_ssh" {
  description = "Permite SSH (22) desde el rango de IAP para acceder a la VM sin IP pública."
  type        = bool
  default     = true
}
