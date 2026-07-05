#!/usr/bin/env bash
# Build Flutter Web sur Vercel (Linux).
set -euo pipefail

cd "$(dirname "$0")/.."
PROJECT_DIR="$(pwd)"

FLUTTER_CHANNEL="${FLUTTER_CHANNEL:-stable}"
FLUTTER_HOME="${FLUTTER_HOME:-$PROJECT_DIR/.flutter-sdk}"

echo ">> Dréba VTC — build Vercel"
echo ">> Projet: $PROJECT_DIR"

if [ ! -x "$FLUTTER_HOME/bin/flutter" ]; then
  echo ">> Installation Flutter ($FLUTTER_CHANNEL)..."
  rm -rf "$FLUTTER_HOME"
  git clone https://github.com/flutter/flutter.git -b "$FLUTTER_CHANNEL" --depth 1 "$FLUTTER_HOME"
fi

export PATH="$FLUTTER_HOME/bin:$PATH"

flutter config --enable-web --no-analytics
flutter --version
flutter precache --web
flutter pub get

echo ">> flutter analyze (bloque le build si erreurs ou warnings)"
flutter analyze --no-fatal-infos lib/
echo ">> Analyse OK"

if [ -n "${GOOGLE_SIGNIN_CLIENT_ID:-}" ]; then
  echo ">> Injection Google Sign-In client ID"
  if [ -f web/index.html ]; then
    sed -i "s|content=\"[^\"]*\\.apps\\.googleusercontent\\.com\"|content=\"${GOOGLE_SIGNIN_CLIENT_ID}\"|g" web/index.html || true
  fi
  node scripts/inject_web_client_id.js 2>/dev/null || true
fi

# dart-define optionnels (variables Vercel → Environment Variables)
DART_DEFINES=()
_add_define() {
  local name="$1"
  local val="${!name:-}"
  if [ -n "$val" ]; then
    DART_DEFINES+=("--dart-define=${name}=${val}")
  fi
}

_add_define FIREBASE_WEB_API_KEY
_add_define FIREBASE_WEB_APP_ID
_add_define FIREBASE_WEB_MESSAGING_SENDER_ID
_add_define FIREBASE_WEB_PROJECT_ID
_add_define FIREBASE_WEB_STORAGE_BUCKET
_add_define FIREBASE_WEB_AUTH_DOMAIN
_add_define FIREBASE_WEB_MEASUREMENT_ID
_add_define SENTRY_DSN
# Clé Maps dédiée — PAS une clé Firebase (Bavv = Android, D0Fv = Web).
_DEFAULT_MAPS_KEY="AIzaSyDEtdjGN2Qe9xxVZZjZBTdWdhp_o6-jedU"
_is_firebase_maps_key() {
  case "$1" in
    AIzaSyBavv*|AIzaSyD0Fv*) return 0 ;;
    *) return 1 ;;
  esac
}
if [ -n "${GOOGLE_MAPS_API_KEY:-}" ]; then
  if _is_firebase_maps_key "${GOOGLE_MAPS_API_KEY}"; then
    echo ">> GOOGLE_MAPS_API_KEY ressemble à une clé Firebase — correction auto."
    export GOOGLE_MAPS_API_KEY="$_DEFAULT_MAPS_KEY"
  elif [ -n "${FIREBASE_WEB_API_KEY:-}" ] && [ "${GOOGLE_MAPS_API_KEY}" = "${FIREBASE_WEB_API_KEY}" ]; then
    echo ">> GOOGLE_MAPS_API_KEY = FIREBASE_WEB_API_KEY — correction auto."
    export GOOGLE_MAPS_API_KEY="$_DEFAULT_MAPS_KEY"
  fi
fi
if [ -z "${GOOGLE_MAPS_API_KEY:-}" ]; then
  export GOOGLE_MAPS_API_KEY="$_DEFAULT_MAPS_KEY"
fi

_add_define GOOGLE_MAPS_API_KEY

if [ -f web/index.html ]; then
  echo ">> Injection clé Google Maps dans web/index.html (${GOOGLE_MAPS_API_KEY:0:12}...)"
  sed -i "s|__GOOGLE_MAPS_API_KEY__|${GOOGLE_MAPS_API_KEY}|g" web/index.html || true
fi

echo ">> flutter build web --release --base-href / --pwa-strategy=none"
flutter build web --release --base-href / --pwa-strategy=none "${DART_DEFINES[@]}"

# Vérifier que la clé Maps injectée n'est pas une clé Firebase
if [ -f build/web/index.html ]; then
  if grep -q '__GOOGLE_MAPS_API_KEY__' build/web/index.html; then
    echo ">> ERREUR: placeholder Maps non remplacé dans build/web/index.html"
    sed -i "s|__GOOGLE_MAPS_API_KEY__|${GOOGLE_MAPS_API_KEY}|g" build/web/index.html || true
  fi
  if grep -q 'AIzaSyBavv' build/web/index.html || grep -q 'AIzaSyD0Fv' build/web/index.html; then
    echo ">> ERREUR: clé Firebase détectée dans Maps — correction build/web/index.html"
    sed -i "s|AIzaSyBavv[^\"&]*|${GOOGLE_MAPS_API_KEY}|g" build/web/index.html || true
    sed -i "s|AIzaSyD0Fv[^\"&]*|${GOOGLE_MAPS_API_KEY}|g" build/web/index.html || true
  fi
  if grep -q 'drebaOnGoogleMapsReady' build/web/index.html; then
    echo ">> Nettoyage callback Maps obsolète dans build/web/index.html"
    sed -i 's|&callback=drebaOnGoogleMapsReady||g' build/web/index.html || true
  fi
  echo ">> Maps key dans build: $(grep -o 'key=[^&"]*' build/web/index.html | head -1 || echo 'non trouvée')"
  rm -f build/web/flutter_service_worker.js
  BUILD_ID=$(date +%s)
  sed -i "s|flutter_bootstrap.js|flutter_bootstrap.js?v=${BUILD_ID}|g" build/web/index.html || true
  echo ">> Service worker supprimé, cache-bust v=${BUILD_ID}"
fi

# PWA : URL de démarrage à la racine (pas /app/ Firebase)
if [ -f build/web/manifest.json ]; then
  sed -i 's|"start_url": "/app/"|"start_url": "."|g' build/web/manifest.json || true
fi

echo ">> Build terminé: build/web"
