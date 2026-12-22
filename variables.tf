variable "project_id" {
  description = "ID del proyecto de GCP."
  type        = string
}

variable "vpc_name" {
  description = "Nombre de la VPC custom"
  type        = string
  default     = "bd-vpc"
}

variable "region" {
  description = "Región por defecto de los recursos."
  type        = string
  default     = "europe-west1"
}

variable "vpc_subnet_name" {
  description = "Nombre de la subred de la VPC."
  type        = string
  default     = "bd-subnet"
}

variable "vpc_subnet_cidr" {
  description = "CIDR de la subred. No debe solapar con el de la VPC del proyecto "
  type        = string
  default     = "10.20.0.0/24"
}

variable "vpc_peerings" {
  description = <<-EOT
    Peerings con VPCs de otros proyectos: nombre del peering => { peer_network, ... }.
    peer_network = "projects/<proyecto>/global/networks/<red>". Vacío = sin peering.
    El peering debe crearse también en el otro extremo para que pase a ACTIVE.
  EOT
  type = map(object({
    peer_network         = string
    export_custom_routes = optional(bool, false)
    import_custom_routes = optional(bool, false)
  }))
  # Peering desactivado hasta que el otro proyecto cree el suyo hacia esta VPC. Para activarlo:
  #   bd-to-pruebas-r4 = { peer_network = "projects/pruebas-r4/global/networks/pruebas-vpc" }
  default = {}
}

variable "postgres_source_ranges" {
  description = "CIDRs autorizados a conectar a PostgreSQL (5432), p. ej. las subredes de los proyectos con peering."
  type        = list(string)
  default     = ["10.10.0.0/24"]
}

variable "vm_zone" {
  description = "Zona de la VM de PostgreSQL (debe pertenecer a var.region)."
  type        = string
  default     = "europe-west1-b"
}

variable "vm_name" {
  description = "Nombre de la VM de PostgreSQL."
  type        = string
  default     = "postgres-db"
}

variable "vm_data_disk_size_gb" {
  description = "Tamaño en GB del disco de datos de PostgreSQL."
  type        = number
  default     = 20
}
