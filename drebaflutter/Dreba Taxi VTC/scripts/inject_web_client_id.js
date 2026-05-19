/**
 * Injecte le Web Client ID Google dans web/index.html.
 * Sources (dans l'ordre) : variable d'environnement GOOGLE_SIGNIN_CLIENT_ID, puis fichier .env.local (gitignored).
 * À lancer avant `flutter build web` en prod ou une fois en dev après avoir créé .env.local.
 *
 * Usage:
 *   Créer .env.local à la racine avec : GOOGLE_SIGNIN_CLIENT_ID=xxx.apps.googleusercontent.com
 *   Puis : node scripts/inject_web_client_id.js
 *   Prod (CI) : GOOGLE_SIGNIN_CLIENT_ID=xxx node scripts/inject_web_client_id.js
 */

const fs = require('fs');
const path = require('path');

function getClientId() {
  if (process.env.GOOGLE_SIGNIN_CLIENT_ID && process.env.GOOGLE_SIGNIN_CLIENT_ID.trim()) {
    return process.env.GOOGLE_SIGNIN_CLIENT_ID.trim();
  }
  const envPath = path.join(__dirname, '..', '.env.local');
  if (fs.existsSync(envPath)) {
    const content = fs.readFileSync(envPath, 'utf8');
    const m = content.match(/GOOGLE_SIGNIN_CLIENT_ID\s*=\s*([^\r\n]+)/);
    if (m) return m[1].trim().replace(/^["']|["']$/g, '');
  }
  return null;
}

const clientId = getClientId();
const indexPath = path.join(__dirname, '..', 'web', 'index.html');

if (!fs.existsSync(indexPath)) {
  console.warn('scripts/inject_web_client_id.js: web/index.html introuvable.');
  process.exit(0);
}

let html = fs.readFileSync(indexPath, 'utf8');
const placeholder = '__GOOGLE_SIGNIN_CLIENT_ID__';

if (clientId) {
  html = html.replace(new RegExp(placeholder.replace(/\./g, '\\.'), 'g'), clientId);
  fs.writeFileSync(indexPath, html);
  console.log('scripts/inject_web_client_id.js: GOOGLE_SIGNIN_CLIENT_ID injecté.');
} else if (html.includes(placeholder)) {
  console.warn('scripts/inject_web_client_id.js: Définissez GOOGLE_SIGNIN_CLIENT_ID (env ou .env.local) puis relancez.');
}
