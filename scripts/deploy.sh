#!/usr/bin/env bash
# Pune în producție o versiune: backup, schimbă ARENDA_TAG, pull, restart, așteaptă să răspundă aplicația.
# Dacă nu răspunde la timp, pornește din nou versiunea anterioară și deploy-ul eșuează.
#
#   scripts/deploy.sh 3598903        # tag = primele 7 caractere ale sha-ului commit-ului
#
# Se rulează ca root pe server, din checkout (/root/repo/ferma_agricola_arenda). Rollback = aceeași comandă
# cu un tag mai vechi; cel anterior e în .deploy/previous.
# Se pot suprascrie pentru test: ENV_FILE, COMPOSE_FILES, STATE_DIR, LOCK_FILE, READY_TIMEOUT, plus BACKUP_DIR din backup.sh.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
cd "$(dirname "$here")"

tag=${1:?folosire: scripts/deploy.sh <tag de 7 caractere>}
[[ $tag =~ ^[0-9a-f]{7}$ ]] || { echo "deploy: tag-ul trebuie să fie 7 caractere hex, nu '$tag'" >&2; exit 2; }

ENV_FILE=${ENV_FILE:-.env}
STATE_DIR=${STATE_DIR:-.deploy}
# Trebuie să fie pe un sistem de fișiere local: flock nu ține pe unele share-uri de rețea sau de VM.
LOCK_FILE=${LOCK_FILE:-/run/ferma-arenda-deploy.lock}
READY_TIMEOUT=${READY_TIMEOUT:-60}
read -ra compose_files <<< "${COMPOSE_FILES:--f docker-compose.yml -f docker-compose.prod.yml}"
compose() { docker compose --env-file "$ENV_FILE" "${compose_files[@]}" "$@"; }
log() { echo "[deploy $(date -u +%H:%M:%S)] $*"; }

# Un singur deploy odată: al doilea așteaptă aici (lock-ul se eliberează când procesul se termină, oricum s-ar termina).
exec 9>"$LOCK_FILE"
if ! flock -n 9; then
  log "rulează alt deploy; aștept să se termine"
  flock 9
fi

[[ -f $ENV_FILE ]] || { echo "deploy: $ENV_FILE nu există" >&2; exit 1; }
current_tag() { sed -n 's/^ARENDA_TAG=//p' "$ENV_FILE" | tail -1; }
set_tag() {
  if grep -q '^ARENDA_TAG=' "$ENV_FILE"; then
    sed -i.bak "s/^ARENDA_TAG=.*/ARENDA_TAG=$1/" "$ENV_FILE" && rm -f "$ENV_FILE.bak"
  else
    printf '\nARENDA_TAG=%s\n' "$1" >> "$ENV_FILE"
  fi
}
# /api/health răspunde când PocketBase a pornit, adică după ce a deschis baza și a aplicat migrațiile.
ready() { compose exec -T app wget -qO /dev/null http://127.0.0.1:8090/api/health 2>/dev/null; }
wait_ready() {
  local deadline=$((SECONDS + READY_TIMEOUT))
  until ready; do
    ((SECONDS < deadline)) || return 1
    sleep 3
  done
}

previous=$(current_tag)
previous=${previous:-latest}
log "deploy $tag (rulează acum: $previous)"

# 1. Întâi backup: dacă eșuează, nu se schimbă nimic. La primul deploy nu rulează nimic, deci nu e ce salva.
backup_file="niciunul (primul deploy)"
if [[ -n $(compose ps -q app 2>/dev/null) ]]; then
  backup_line=$("$here/backup.sh" "pre-deploy-$tag")
  echo "$backup_line"
  backup_file=$(sed -n 's/^backup: \([^ ]*\) .*/\1/p' <<< "$backup_line" | head -1)
fi

# 2. Pull înainte să atingem stiva care rulează: o imagine lipsă eșuează aici, cu producția neschimbată.
if ! ARENDA_TAG=$tag compose pull --quiet; then
  log "EȘUAT: nu s-a putut descărca imaginea pentru $tag; producția rulează în continuare $previous"
  exit 1
fi

# 3. Schimbă și repornește.
set_tag "$tag"
compose up -d --no-build --quiet-pull

# 4. Gata, sau repune versiunea anterioară.
if wait_ready; then
  mkdir -p "$STATE_DIR"
  [[ -f $STATE_DIR/current && $(cat "$STATE_DIR/current") != "$tag" ]] && cp "$STATE_DIR/current" "$STATE_DIR/previous"
  echo "$tag" > "$STATE_DIR/current"
  # Doar imaginile nefolosite ale acestei aplicații; ale altor aplicații nu se ating.
  docker image prune -af --filter "label=org.opencontainers.image.source=https://github.com/georgePopaEv/ferma_agricola_arenda" > /dev/null
  log "OK: $tag rulează la https://$(sed -n 's/^SITE_DOMAIN=//p' "$ENV_FILE" | tail -1)"
else
  log "EȘUAT: aplicația nu a răspuns în ${READY_TIMEOUT}s; pornesc din nou $previous"
  compose logs --tail 40 app || true
  set_tag "$previous"
  compose up -d --no-build --quiet-pull
  if wait_ready; then log "$previous rulează din nou"; else log "ATENȚIE: nici $previous nu răspunde; verifică serverul"; fi
  log "backup făcut înainte de acest deploy: $backup_file"
  exit 1
fi
