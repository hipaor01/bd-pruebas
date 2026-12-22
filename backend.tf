terraform {
  required_version = ">= 1.5.0"

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = ">= 6.0"
    }
  }

  # El bucket se pasa en `terraform init -backend-config="bucket=<bucket>"` (lo crea bootstrap-bd.sh).
  backend "gcs" {
    prefix = "bd-pruebas"
  }
}
