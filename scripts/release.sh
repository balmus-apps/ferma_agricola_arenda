#!/usr/bin/env bash
# Construiește imaginea pentru server (linux/amd64) și o urcă în GitHub Container Registry.
# Variantă de rezervă când GitHub Actions nu e disponibil; workflow-ul Release face același lucru la fiecare push pe main.
#
#   scripts/release.sh            # build + push, cu tag-urile <sha de 7 caractere> și latest
#   PUSH=0 scripts/release.sh     # doar build, ca verificare
#
# Login o singură dată pe mașina asta (token-ul gh are nevoie de write:packages):
#   gh auth token | docker login ghcr.io -u <utilizator-github> --password-stdin
set -euo pipefail
cd "$(dirname "$0")/.."

REGISTRY=${ARENDA_REGISTRY:-ghcr.io/georgepopaev}
PLATFORM=${PLATFORM:-linux/amd64}
# Exact 7 caractere, ca în workflow-ul Release: `git rev-parse --short` poate da mai multe pe unele clone.
TAG=$(git rev-parse HEAD | cut -c1-7)
PUSH=${PUSH:-1}

if [[ $PUSH == 1 && -n $(git status --porcelain) ]]; then
  echo "Există modificări necomise; fă commit întâi, ca tag-ul $TAG să corespundă imaginii." >&2
  exit 1
fi

output=$([[ $PUSH == 1 ]] && echo "--push" || echo "--output=type=cacheonly")

echo "==> $REGISTRY/ferma-arenda:$TAG ($PLATFORM)"
docker buildx build --platform "$PLATFORM" "$output" \
  --label org.opencontainers.image.source=https://github.com/georgePopaEv/ferma_agricola_arenda \
  --label org.opencontainers.image.revision="$(git rev-parse HEAD)" \
  -t "$REGISTRY/ferma-arenda:$TAG" -t "$REGISTRY/ferma-arenda:latest" .

if [[ $PUSH == 1 ]]; then
  echo "Urcat $TAG. Pune-l în producție pe server, ca root: scripts/deploy.sh $TAG (DEPLOY.md)."
fi
