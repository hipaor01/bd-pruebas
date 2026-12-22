#!/bin/bash
# Script de arranque de PostgreSQL (Debian 12). Idempotente: se ejecuta en cada arranque.
# Plantilla de Terraform: solo se sustituye la variable source_ranges.
set -euo pipefail

DATA_DEV=/dev/disk/by-id/google-data
MOUNT=/mnt/pgdata
SOURCE_RANGES="${source_ranges}"

export DEBIAN_FRONTEND=noninteractive

# 1. Disco de datos: formatear solo si es nuevo y montar por UUID.
if [ -b "$DATA_DEV" ]; then
  blkid "$DATA_DEV" >/dev/null 2>&1 || mkfs.ext4 -m 0 -F "$DATA_DEV"
  mkdir -p "$MOUNT"
  UUID=$(blkid -s UUID -o value "$DATA_DEV")
  grep -q "$UUID" /etc/fstab || echo "UUID=$UUID $MOUNT ext4 discard,defaults,nofail 0 2" >> /etc/fstab
  mountpoint -q "$MOUNT" || mount "$MOUNT"
fi

# 2. Instalar PostgreSQL si no está.
if ! command -v psql >/dev/null 2>&1; then
  apt-get update
  apt-get install -y postgresql
fi

PGVER=$(ls /etc/postgresql | sort -V | tail -n 1)
CONF_DIR=/etc/postgresql/$PGVER/main
PGDATA_NEW=$MOUNT/postgresql/$PGVER/main

# 3. Mover el datadir al disco de datos (solo la primera vez).
# Se considera migrado solo si existe PG_VERSION (un directorio vacío o a medias no cuenta).
# Se copia a un directorio temporal y se renombra al final, para que un fallo a mitad
# no deje un destino incompleto que parezca válido.
if mountpoint -q "$MOUNT" && [ ! -f "$PGDATA_NEW/PG_VERSION" ]; then
  systemctl stop postgresql
  rm -rf "$PGDATA_NEW" "$PGDATA_NEW.tmp"
  mkdir -p "$(dirname "$PGDATA_NEW")"
  cp -a /var/lib/postgresql/$PGVER/main/. "$PGDATA_NEW.tmp"
  mv "$PGDATA_NEW.tmp" "$PGDATA_NEW"
  chown -R postgres:postgres "$MOUNT/postgresql"
  chmod 700 "$PGDATA_NEW"
fi

# 4. Configuración: escucha en la IP interna y ajustes para 1 GB de RAM.
INTERNAL_IP=$(curl -s -H "Metadata-Flavor: Google" \
  http://metadata.google.internal/computeMetadata/v1/instance/network-interfaces/0/ip)

{
  echo "listen_addresses = 'localhost,$INTERNAL_IP'"
  echo "shared_buffers = 128MB"
  echo "effective_cache_size = 512MB"
  echo "max_connections = 50"
  if mountpoint -q "$MOUNT"; then
    echo "data_directory = '$PGDATA_NEW'"
  fi
} > "$CONF_DIR/conf.d/10-terraform.conf"

# 5. pg_hba: bloque gestionado con los CIDRs autorizados (autenticación scram).
sed -i '/# BEGIN terraform/,/# END terraform/d' "$CONF_DIR/pg_hba.conf"
{
  echo "# BEGIN terraform"
  for cidr in $SOURCE_RANGES; do
    echo "host all all $cidr scram-sha-256"
  done
  echo "# END terraform"
} >> "$CONF_DIR/pg_hba.conf"

systemctl enable postgresql
systemctl restart postgresql
