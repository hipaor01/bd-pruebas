variable "project_id" {
  description = "ID del proyecto de GCP donde se crea la VM."
  type        = string
}

variable "region" {
  description = "Región de la VM (debe ser la de la subred)."
  type        = string
}

variable "zone" {
  description = "Zona de la VM (p. ej. europe-west1-b)."
  type        = string
}

variable "name" {
  description = "Nombre de la VM."
  type        = string
}

variable "subnet_id" {
  description = "ID de la subred donde se conecta la VM."
  type        = string
}

variable "machine_type" {
  description = "Tipo de máquina."
  type        = string
  default     = "e2-micro"
}

variable "image" {
  description = "Imagen del disco de arranque."
  type        = string
  default     = "debian-cloud/debian-12"
}

variable "boot_disk_size_gb" {
  description = "Tamaño del disco de arranque en GB."
  type        = number
  default     = 10
}

variable "boot_disk_type" {
  description = "Tipo del disco de arranque."
  type        = string
  default     = "pd-balanced"
}

variable "data_disk_size_gb" {
  description = "Tamaño en GB de un disco de datos adicional (device_name 'data'). 0 = sin disco extra."
  type        = number
  default     = 0
}

variable "data_disk_type" {
  description = "Tipo del disco de datos."
  type        = string
  default     = "pd-balanced"
}

variable "internal_ip" {
  description = "IP interna fija. null = se reserva una automática de la subred."
  type        = string
  default     = null
}

variable "assign_public_ip" {
  description = "Si es true, asigna IP pública efímera. Por defecto false (salida vía Cloud NAT)."
  type        = bool
  default     = false
}

variable "tags" {
  description = "Network tags (los usan las reglas de firewall)."
  type        = list(string)
  default     = []
}

variable "labels" {
  description = "Labels aplicados a la VM y sus discos."
  type        = map(string)
  default     = {}
}

variable "metadata" {
  description = "Metadatos adicionales de la instancia."
  type        = map(string)
  default     = {}
}

variable "startup_script" {
  description = "Script de arranque (se ejecuta en cada arranque, debe ser idempotente)."
  type        = string
  default     = null
}

variable "service_account_id" {
  description = "account_id de la SA a crear (6-30 caracteres). Por defecto, el nombre de la VM."
  type        = string
  default     = null
}

variable "service_account_roles" {
  description = "Roles de proyecto para la SA de la VM."
  type        = list(string)
  default = [
    "roles/logging.logWriter",
    "roles/monitoring.metricWriter",
  ]
}
