/**
 * Injecte GOOGLE_MAPS_API_KEY dans web/index.html (placeholder).
 * Sources : env, .env.local, dart_define.json — même fallback que
 * scripts/vercel_build.sh et api/_maps_api_key.js.
 *
 *   node scripts/inject_maps_api_key.js
 *   GOOGLE_MAPS_API_KEY=xxx node scripts/inject_maps_api_key.js
 */
const fs = require('fs');
const path = require('path');

const FALLBACK = 'AIzaSyDEtdjGN2Qe9xxVZZjZBTdWdhp_o6-jedU';
const PLACEHOLDER = '__GOOGLE_MAPS_API_KEY__';

function isFirebaseKey(key) {
  return /^AIzaSyBavv/.test(key) || /^AIzaSyD0Fv/.test(key);
}

function readEnvFile(filePath, name) {
  if (!fs.existsSync(filePath)) return null;
  const content = fs.readFileSync(filePath, 'utf8');
  const match = content.match(new RegExp(`${name}\\s*[=:]\\s*["']?([^\\r\\n"']+)`));
  return match ? match[1].trim() : null;
}

function resolveKey() {
  const fromEnv = (process.env.GOOGLE_MAPS_API_KEY || '').trim();
  if (fromEnv && !isFirebaseKey(fromEnv)) return fromEnv;

  const root = path.join(__dirname, '..');
  const fromLocal = readEnvFile(path.join(root, '.env.local'), 'GOOGLE_MAPS_API_KEY');
  if (fromLocal && !isFirebaseKey(fromLocal)) return fromLocal;

  const dartDefinePath = path.join(root, 'dart_define.json');
  if (fs.existsSync(dartDefinePath)) {
    try {
      const json = JSON.parse(fs.readFileSync(dartDefinePath, 'utf8'));
      const fromDart = String(json.GOOGLE_MAPS_API_KEY || '').trim();
      if (fromDart && !isFirebaseKey(fromDart)) return fromDart;
    } catch (_) {}
  }

  return FALLBACK;
}

const indexPath = path.join(__dirname, '..', 'web', 'index.html');
if (!fs.existsSync(indexPath)) {
  console.warn('scripts/inject_maps_api_key.js: web/index.html introuvable.');
  process.exit(0);
}

const key = resolveKey();
let html = fs.readFileSync(indexPath, 'utf8');
if (!html.includes(PLACEHOLDER)) {
  console.log('scripts/inject_maps_api_key.js: aucun placeholder à remplacer.');
  process.exit(0);
}

html = html.split(PLACEHOLDER).join(key);
fs.writeFileSync(indexPath, html);
console.log(`scripts/inject_maps_api_key.js: clé injectée (${key.slice(0, 12)}...).`);
