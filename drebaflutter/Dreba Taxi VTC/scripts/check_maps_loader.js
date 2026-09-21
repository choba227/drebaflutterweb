/**
 * Vérifie que le loader Maps de web/index.html reste du JS valide
 * après les substitutions Vercel (placeholder + clés Firebase).
 *
 *   node scripts/check_maps_loader.js
 *   node scripts/check_maps_loader.js build/web/index.html
 *
 * Sans argument : simule le build (clé Maps, clé Firebase, sed trop large
 * historique) sur web/index.html. Avec un fichier : contrôle le HTML livré.
 */
const fs = require('fs');
const path = require('path');

const FALLBACK = 'AIzaSyDEtdjGN2Qe9xxVZZjZBTdWdhp_o6-jedU';
const FIREBASE_WEB = 'AIzaSyBavvSTTFFCODF8_YLVVsfKaXgJXhbv3PA';
const PLACEHOLDER = '__GOOGLE_MAPS_API_KEY__';

function extractLoader(html) {
  const tagged = html.match(
    /<script[^>]*data-dreba-maps-loader[^>]*>([\s\S]*?)<\/script>/,
  );
  if (tagged) return tagged[1];

  const scripts = [...html.matchAll(/<script(?![^>]+src=)[^>]*>([\s\S]*?)<\/script>/g)].map(
    (m) => m[1],
  );
  const loader = scripts.find(
    (s) =>
      s.includes('maps.googleapis') ||
      s.includes(PLACEHOLDER) ||
      s.includes('DEtdjGN2Qe9xxVZZjZBTdWdhp') ||
      (s.includes('fallback') && s.includes('AIzaSy')),
  );
  if (!loader) {
    throw new Error('Maps loader script introuvable dans index.html');
  }
  return loader;
}

function assertParses(loader, label) {
  try {
    // eslint-disable-next-line no-new-func
    new Function(loader);
  } catch (err) {
    throw new Error(`${label}: JS invalide — ${err.message}\n---\n${loader}\n---`);
  }
}

/** Sed trop large qui a grisé la carte en prod (AIzaSyBavv jusqu'au prochain " ou &). */
function applyLegacyWideSed(html, key) {
  return html.replace(/AIzaSyBavv[^"&]*/g, key).replace(/AIzaSyD0Fv[^"&]*/g, key);
}

function applySafeKeyRewrite(html, key) {
  return html.replace(/AIzaSy(Bavv|D0Fv)[A-Za-z0-9_-]{20,}/g, key);
}

function applyPlaceholder(html, key) {
  return html.split(PLACEHOLDER).join(key);
}

function checkBuiltFile(filePath) {
  const html = fs.readFileSync(filePath, 'utf8');
  if (html.includes(PLACEHOLDER)) {
    throw new Error(`${filePath}: placeholder Maps non remplacé`);
  }
  const loader = extractLoader(html);
  assertParses(loader, filePath);
  if (!/AIzaSy[A-Za-z0-9_-]{10,}/.test(loader) && !loader.includes('maps.googleapis')) {
    throw new Error(`${filePath}: pas de clé Maps ni d'URL SDK`);
  }
  console.log(`check_maps_loader.js: OK (${filePath})`);
}

function checkSourceSimulations() {
  const indexPath = path.join(__dirname, '..', 'web', 'index.html');
  const source = fs.readFileSync(indexPath, 'utf8');

  const cases = [
    ['local (placeholder intact)', source],
    // Clé Maps + ancien sed trop large : le loader ne doit plus être mangé.
    [
      'vercel + clé Maps + sed historique',
      applyLegacyWideSed(applyPlaceholder(source, FALLBACK), FALLBACK),
    ],
    // Clé Firebase injectée : le JS reste valide, le runtime bascule au fallback.
    ['vercel + clé Firebase (sans sed large)', applyPlaceholder(source, FIREBASE_WEB)],
    [
      'vercel + clé Firebase + sed sûr',
      applySafeKeyRewrite(applyPlaceholder(source, FIREBASE_WEB), FALLBACK),
    ],
  ];
  for (const [label, html] of cases) {
    assertParses(extractLoader(html), label);
  }

  // Garde-fou : le sed historique doit encore casser l'ancien loader.
  const oldLoader =
    "if (key.indexOf('AIzaSyBavv') === 0 || key.indexOf('AIzaSyD0Fv') === 0) {\n" +
    '  key = fallback;\n' +
    '}';
  const smashed = applyLegacyWideSed(oldLoader, FALLBACK);
  let smashedThrew = false;
  try {
    // eslint-disable-next-line no-new-func
    new Function(smashed);
  } catch (_) {
    smashedThrew = true;
  }
  if (!smashedThrew) {
    throw new Error('attendu: le sed historique casse l’ancien loader');
  }

  console.log('check_maps_loader.js: OK (local + simulations Vercel)');
}

function main() {
  const arg = process.argv[2];
  if (arg) {
    checkBuiltFile(arg);
    return;
  }
  checkSourceSimulations();
}

try {
  main();
} catch (err) {
  console.error(`check_maps_loader.js: ${err.message}`);
  process.exit(1);
}
