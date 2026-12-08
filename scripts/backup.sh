#!/usr/bin/env bash
# Face backup la datele aplicației (volumul /pb/pb_data: baza SQLite și fișierele încărcate) ca .tar.gz.
# Păstrează cele mai noi KEEP backup-uri (nocturne, dinainte de deploy și manuale, împreună).
#
#   scripts/backup.sh nightly         # eticheta intră în numele fișierului
#
# Afișează o linie: "backup: <fișier> <mărime>". Restaurare: DEPLOY.md, "Restaurarea unui backup".
# Se pot suprascrie: ENV_FILE, COMPOSE_FILES, BACKUP_DIR, KEEP.
set -euo pipefail
cd "$(dirname "$0")/.."

label=${1:-manual}
[[ $label =~ ^[A-Za-z0-9._-]+$ ]] || { echo "backup: eticheta poate conține doar litere, cifre, . _ -" >&2; exit 2; }
ENV_FILE=${ENV_FILE:-.env}
BACKUP_DIR=${BACKUP_DIR:-/root/backups/ferma-arenda}
KEEP=${KEEP:-14}
read -ra compose_files <<< "${COMPOSE_FILES:--f docker-compose.yml -f docker-compose.prod.yml}"
env_args=()
[[ -f $ENV_FILE ]] && env_args=(--env-file "$ENV_FILE")
compose() { docker compose ${env_args[@]+"${env_args[@]}"} "${compose_files[@]}" "$@"; }

mkdir -p "$BACKUP_DIR"
chmod 700 "$BACKUP_DIR"
file=$BACKUP_DIR/ferma-arenda-$(date -u +%Y%m%dT%H%M%SZ)-$label.tar.gz

# Rulează în containerul aplicației, deci scriptul nu are nevoie de numele volumului sau de altă imagine.
# Bazele (*.db) se copiază cu `sqlite3 .backup`: un tar simplu peste o bază SQLite în uz (cu -wal/-shm)
# poate da o copie stricată. Restul (storage/ cu fișierele încărcate) se copiază ca atare;
# backups/ (backup-urile făcute din admin-ul PocketBase) se sare.
snapshot='
set -eu
dst=$(mktemp -d)
trap "rm -rf \"$dst\"" EXIT
cd /pb/pb_data
for f in *; do
  [ -e "$f" ] || continue
  case $f in
    backups|*.db-wal|*.db-shm) ;;
    *.db) sqlite3 "$f" ".backup '\''$dst/$f'\''" ;;
    *) cp -a "$f" "$dst/" ;;
  esac
done
tar -czf - -C "$dst" .
'
if ! compose exec -T app sh -c "$snapshot" > "$file.tmp"; then
  rm -f "$file.tmp"
  echo "backup: EȘUAT (rulează aplicația?)" >&2
  exit 1
fi
mv "$file.tmp" "$file"
echo "backup: $file $(du -h "$file" | cut -f1)"

# Șterge cele mai vechi peste KEEP.
find "$BACKUP_DIR" -maxdepth 1 -name 'ferma-arenda-*.tar.gz' -print | sort -r | tail -n +$((KEEP + 1)) | xargs -r rm -f --
