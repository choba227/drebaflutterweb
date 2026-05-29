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
# Clé Maps dédiée (2e entrée api_key dans android/app/google-services.json) — PAS la clé Firebase Web.
_DEFAULT_MAPS_KEY="AIzaSyDEtdjGN2Qe9xxVZZjZBTdWdhp_o6-jedU"
if [ -n "${GOOGLE_MAPS_API_KEY:-}" ] && [ -n "${FIREBASE_WEB_API_KEY:-}" ]; then
  if [ "${GOOGLE_MAPS_API_KEY}" = "${FIREBASE_WEB_API_KEY}" ]; then
    echo ">> ERREUR CONFIG: GOOGLE_MAPS_API_KEY = FIREBASE_WEB_API_KEY sur Vercel."
    echo ">> La clé Firebase (AIzaSyBavv...) ne sert pas à Maps JavaScript."
    echo ">> Correction auto: utilisation de la clé Maps Android (${_DEFAULT_MAPS_KEY:0:12}...)."
    export GOOGLE_MAPS_API_KEY="$_DEFAULT_MAPS_KEY"
  fi
fi
if [ -z "${GOOGLE_MAPS_API_KEY:-}" ]; then
  export GOOGLE_MAPS_API_KEY="$_DEFAULT_MAPS_KEY"
fi

_add_define GOOGLE_MAPS_API_KEY

if [ -f web/index.html ]; then
  echo ">> Injection clé Google Maps dans web/index.html"
  sed -i "s|key=[A-Za-z0-9_-]*|key=${GOOGLE_MAPS_API_KEY}|g" web/index.html || true
fi

echo ">> flutter build web --release --base-href /"
flutter build web --release --base-href / "${DART_DEFINES[@]}"

# PWA : URL de démarrage à la racine (pas /app/ Firebase)
if [ -f build/web/manifest.json ]; then
  sed -i 's|"start_url": "/app/"|"start_url": "."|g' build/web/manifest.json || true
fi

echo ">> Build terminé: build/web"
