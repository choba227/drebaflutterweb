#!/usr/bin/env bash
# Copie site-assets/sw.js vers le repo testvtc (racine Firebase Hosting).
# Usage :
#   TESTVTC_ROOT=/chemin/vers/testvtc ./scripts/sync_sw_to_testvtc.sh
#   TESTVTC_REPO_URL=https://github.com/ORG/testvtc.git ./scripts/sync_sw_to_testvtc.sh

set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SRC="$ROOT/site-assets/sw.js"
TESTVTC_ROOT="${TESTVTC_ROOT:-}"
TESTVTC_REPO_URL="${TESTVTC_REPO_URL:-}"
WORK_DIR=""

cleanup() {
  if [[ -n "$WORK_DIR" && -d "$WORK_DIR" ]]; then
    rm -rf "$WORK_DIR"
  fi
}
trap cleanup EXIT

if [[ ! -f "$SRC" ]]; then
  echo "ERREUR: $SRC introuvable" >&2
  exit 1
fi

if [[ -z "$TESTVTC_ROOT" && -n "$TESTVTC_REPO_URL" ]]; then
  WORK_DIR="$(mktemp -d)"
  echo ">> Clone $TESTVTC_REPO_URL"
  git clone "$TESTVTC_REPO_URL" "$WORK_DIR/repo"
  TESTVTC_ROOT="$WORK_DIR/repo"
fi

if [[ -z "$TESTVTC_ROOT" ]]; then
  echo "ERREUR: définir TESTVTC_ROOT ou TESTVTC_REPO_URL" >&2
  exit 1
fi

if [[ ! -d "$TESTVTC_ROOT" ]]; then
  echo "ERREUR: dossier testvtc introuvable: $TESTVTC_ROOT" >&2
  exit 1
fi

cp "$SRC" "$TESTVTC_ROOT/sw.js"
echo ">> sw.js copié -> $TESTVTC_ROOT/sw.js"

if [[ -d "$TESTVTC_ROOT/.git" ]]; then
  cd "$TESTVTC_ROOT"
  if git diff --quiet sw.js; then
    echo ">> Aucun changement sur sw.js"
    exit 0
  fi
  git add sw.js
  git commit -m "fix: service worker sw.js (réponse Response valide hors ligne)"
  if [[ "${PUSH:-1}" == "1" ]]; then
    git push
    echo ">> Push testvtc OK"
  else
    echo ">> Commit local créé (PUSH=0, pas de push)"
  fi
fi
