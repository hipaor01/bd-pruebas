#!/usr/bin/env bash
# Bootstrap único de GCP para bd-pruebas (VPC + peering + Cloud NAT + firewall + VM PostgreSQL).
# Idempotente: se puede relanzar.
#
# Crea lo que Terraform necesita ANTES de poder ejecutarse:
#   - APIs necesarias
#   - Bucket GCS para el state (versionado)
#   - Service account del pipeline con permisos mínimos para ESTE proyecto
#   - Workload Identity Pool/Provider para GitHub Actions (OIDC, sin claves JSON)
#
# Uso:
#   PROJECT_ID=mi-proyecto GITHUB_REPO=owner/repo ./scripts/bootstrap-bd.sh
#   PROJECT_ID=mi-proyecto GITHUB_REPO=owner/repo ./scripts/bootstrap-bd.sh --set-github-vars   # requiere `gh`
#
# Requisitos: gcloud autenticado con permisos de Owner (o equivalentes) sobre el
# proyecto, que ya debe existir.
set -euo pipefail

: "${PROJECT_ID:?Define PROJECT_ID, p. ej. PROJECT_ID=mi-proyecto GITHUB_REPO=owner/repo $0}"
: "${GITHUB_REPO:?Define GITHUB_REPO, p. ej. owner/repo}"
REGION="${REGION:-europe-west1}"
GITHUB_OWNER="${GITHUB_REPO%%/*}"
STATE_BUCKET="${STATE_BUCKET:-${PROJECT_ID}-tfstate}"
SA_NAME="${SA_NAME:-terraform-pipeline}"
POOL_ID="${POOL_ID:-github-pool}"
PROVIDER_ID="${PROVIDER_ID:-github-provider}"
# Roles que el módulo vm-instance concede a la SA de la VM (var.service_account_roles).
# El pipeline SOLO podrá conceder estos roles a nivel de proyecto (ver condición IAM abajo).
# Si cambias service_account_roles en Terraform, actualiza esta lista (separada por espacios).
VM_SA_ROLES="${VM_SA_ROLES:-roles/logging.logWriter roles/monitoring.metricWriter}"

SA_EMAIL="${SA_NAME}@${PROJECT_ID}.iam.gserviceaccount.com"
SET_GITHUB_VARS=false
[[ "${1:-}" == "--set-github-vars" ]] && SET_GITHUB_VARS=true

log() { printf '\n==> %s\n' "$*"; }

# Reintenta un comando: IAM es eventualmente consistente y recursos recién
# creados (p. ej. la service account) tardan unos segundos en ser visibles.
retry() {
  local attempts=8 delay=5 i
  for ((i = 1; i <= attempts; i++)); do
    "$@" && return 0
    if ((i < attempts)); then
      echo "  Reintentando en ${delay}s (${i}/${attempts})..." >&2
      sleep "$delay"
    fi
  done
  return 1
}

# Concede un rol de proyecto a la SA del pipeline. Argumentos: rol [fichero-de-condición].
grant_project_role() {
  local role="$1" condition_file="${2:-}"
  if [[ -n "$condition_file" ]]; then
    retry gcloud projects add-iam-policy-binding "$PROJECT_ID" \
      --member "serviceAccount:${SA_EMAIL}" --role "$role" \
      --condition-from-file "$condition_file" >/dev/null
  else
    retry gcloud projects add-iam-policy-binding "$PROJECT_ID" \
      --member "serviceAccount:${SA_EMAIL}" --role "$role" \
      --condition=None >/dev/null
  fi
}

PROJECT_NUMBER="$(gcloud projects describe "$PROJECT_ID" --format='value(projectNumber)')"

log "Habilitando APIs"
# compute: VPC, subred, peering, NAT, firewall y VM. serviceusage + cloudresourcemanager:
# los usa Terraform (google_project_service e IAM de proyecto). iam*/sts: service accounts y OIDC.
gcloud services enable \
  compute.googleapis.com \
  storage.googleapis.com \
  iam.googleapis.com \
  iamcredentials.googleapis.com \
  sts.googleapis.com \
  serviceusage.googleapis.com \
  cloudresourcemanager.googleapis.com \
  --project "$PROJECT_ID"

log "Bucket de state: gs://${STATE_BUCKET}"
if ! gcloud storage buckets describe "gs://${STATE_BUCKET}" --project "$PROJECT_ID" >/dev/null 2>&1; then
  gcloud storage buckets create "gs://${STATE_BUCKET}" \
    --project "$PROJECT_ID" \
    --location "$REGION" \
    --uniform-bucket-level-access \
    --public-access-prevention
fi
gcloud storage buckets update "gs://${STATE_BUCKET}" --versioning

log "Service account: ${SA_EMAIL}"
if ! gcloud iam service-accounts describe "$SA_EMAIL" --project "$PROJECT_ID" >/dev/null 2>&1; then
  gcloud iam service-accounts create "$SA_NAME" \
    --project "$PROJECT_ID" \
    --display-name "Terraform pipeline (GitHub Actions)"
fi

log "Permisos de la service account (mínimos para este proyecto)"
# State: lectura/escritura de objetos solo en el bucket de state.
retry gcloud storage buckets add-iam-policy-binding "gs://${STATE_BUCKET}" \
  --member "serviceAccount:${SA_EMAIL}" \
  --role roles/storage.objectAdmin >/dev/null

# VPC, subred, peering, router y Cloud NAT (compute.networks.*, subnetworks.*, routers.*).
grant_project_role roles/compute.networkAdmin
# Reglas de firewall: networkAdmin solo puede leerlas, crearlas exige securityAdmin.
grant_project_role roles/compute.securityAdmin
# VM, disco de datos e IP interna reservada (instances.*, disks.*, addresses.*).
grant_project_role roles/compute.instanceAdmin.v1
# Crear/borrar la service account de la VM y gestionar su IAM.
grant_project_role roles/iam.serviceAccountAdmin
# Asignar la SA de la VM a la instancia (iam.serviceAccounts.actAs).
grant_project_role roles/iam.serviceAccountUser
# google_project_service (habilitar compute.googleapis.com).
grant_project_role roles/serviceusage.serviceUsageAdmin

# google_project_iam_member de la SA de la VM. projectIamAdmin permite conceder CUALQUIER
# rol (escalada de privilegios), así que se limita con una condición IAM a los roles de
# VM_SA_ROLES: el pipeline no puede darse a sí mismo (ni a nadie) roles como Owner.
CONDITION_FILE="$(mktemp)"
trap 'rm -f "$CONDITION_FILE"' EXIT
ROLES_LITERAL=""
for r in $VM_SA_ROLES; do ROLES_LITERAL+="${ROLES_LITERAL:+,}'${r}'"; done
cat >"$CONDITION_FILE" <<COND
title: solo-roles-de-la-vm
description: Limita los roles que el pipeline puede conceder a los de la SA de la VM
expression: api.getAttribute('iam.googleapis.com/modifiedGrantsByRole', []).hasOnly([${ROLES_LITERAL}])
COND
grant_project_role roles/resourcemanager.projectIamAdmin "$CONDITION_FILE"

log "Workload Identity Pool: ${POOL_ID}"
if ! gcloud iam workload-identity-pools describe "$POOL_ID" \
  --project "$PROJECT_ID" --location global >/dev/null 2>&1; then
  gcloud iam workload-identity-pools create "$POOL_ID" \
    --project "$PROJECT_ID" --location global \
    --display-name "GitHub Actions"
fi

log "Workload Identity Provider: ${PROVIDER_ID} (restringido al owner ${GITHUB_OWNER})"
# El provider solo restringe por owner; la restricción por repositorio se hace en
# el binding de IAM de la SA del pipeline (más abajo).
PROVIDER_CONDITION="assertion.repository_owner == '${GITHUB_OWNER}'"
if ! gcloud iam workload-identity-pools providers describe "$PROVIDER_ID" \
  --project "$PROJECT_ID" --location global \
  --workload-identity-pool "$POOL_ID" >/dev/null 2>&1; then
  gcloud iam workload-identity-pools providers create-oidc "$PROVIDER_ID" \
    --project "$PROJECT_ID" --location global \
    --workload-identity-pool "$POOL_ID" \
    --display-name "GitHub" \
    --issuer-uri "https://token.actions.githubusercontent.com" \
    --attribute-mapping "google.subject=assertion.sub,attribute.repository=assertion.repository,attribute.ref=assertion.ref" \
    --attribute-condition "$PROVIDER_CONDITION"
else
  gcloud iam workload-identity-pools providers update-oidc "$PROVIDER_ID" \
    --project "$PROJECT_ID" --location global \
    --workload-identity-pool "$POOL_ID" \
    --attribute-condition "$PROVIDER_CONDITION"
fi

log "Permitir que ${GITHUB_REPO} actúe como la service account"
retry gcloud iam service-accounts add-iam-policy-binding "$SA_EMAIL" \
  --project "$PROJECT_ID" \
  --role roles/iam.workloadIdentityUser \
  --member "principalSet://iam.googleapis.com/projects/${PROJECT_NUMBER}/locations/global/workloadIdentityPools/${POOL_ID}/attribute.repository/${GITHUB_REPO}" >/dev/null

WIF_PROVIDER="projects/${PROJECT_NUMBER}/locations/global/workloadIdentityPools/${POOL_ID}/providers/${PROVIDER_ID}"

if $SET_GITHUB_VARS; then
  log "Configurando variables de GitHub Actions en ${GITHUB_REPO}"
  gh variable set GCP_PROJECT_ID --repo "$GITHUB_REPO" --body "$PROJECT_ID"
  gh variable set GCP_WORKLOAD_IDENTITY_PROVIDER --repo "$GITHUB_REPO" --body "$WIF_PROVIDER"
  gh variable set GCP_SERVICE_ACCOUNT --repo "$GITHUB_REPO" --body "$SA_EMAIL"
  gh variable set TF_STATE_BUCKET --repo "$GITHUB_REPO" --body "$STATE_BUCKET"
else
  log "Crea estas variables en GitHub (Settings > Secrets and variables > Actions > Variables)"
  cat <<OUT
GCP_PROJECT_ID                 = ${PROJECT_ID}
GCP_WORKLOAD_IDENTITY_PROVIDER = ${WIF_PROVIDER}
GCP_SERVICE_ACCOUNT            = ${SA_EMAIL}
TF_STATE_BUCKET                = ${STATE_BUCKET}
OUT
fi

log "Hecho. Recuerda crear el environment 'production' en GitHub con Required reviewers."
