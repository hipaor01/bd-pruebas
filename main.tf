provider "google" {
  project = var.project_id
  region  = var.region
}

# VPC que alojará la instancia e2-micro con PostgreSQL, con peering opcional
# hacia otros proyectos (ver var.peerings).
module "vpc_network" {
  source = "./modules/vpc-network"

  project_id  = var.project_id
  region      = var.region
  name        = var.vpc_name
  subnet_name = var.vpc_subnet_name
  subnet_cidr = var.vpc_subnet_cidr
  peerings    = var.vpc_peerings

  postgres_source_ranges = var.postgres_source_ranges
}

# Instancia e2-micro con PostgreSQL. Los datos van en un disco aparte (/mnt/pgdata).
module "postgres_vm" {
  source = "./modules/vm-instance"

  project_id = var.project_id
  region     = var.region
  zone       = var.vm_zone
  name       = var.vm_name
  subnet_id  = module.vpc_network.subnet_id
  tags       = [module.vpc_network.network_tag]

  data_disk_size_gb = var.vm_data_disk_size_gb

  startup_script = templatefile("${path.module}/scripts/postgres-startup.sh.tpl", {
    source_ranges = join(" ", var.postgres_source_ranges)
  })
}
