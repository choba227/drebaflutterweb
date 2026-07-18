/**
 * Proxy Places Autocomplete (évite CORS côté navigateur).
 * Variable Vercel : GOOGLE_MAPS_API_KEY (ou GOOGLE_MAPS_SERVER_KEY).
 *
 * Requis à la racine du repo (même raison que geocode.js).
 */
module.exports = async function handler(req, res) {
  res.setHeader('Access-Control-Allow-Origin', '*');
  res.setHeader('Access-Control-Allow-Methods', 'GET, OPTIONS');
  res.setHeader('Access-Control-Allow-Headers', 'Content-Type');

  if (req.method === 'OPTIONS') {
    res.status(204).end();
    return;
  }

  if (req.method !== 'GET') {
    res.status(405).json({ error: 'Method not allowed' });
    return;
  }

  const key = require('./_maps_api_key');

  const params = new URLSearchParams(req.query);
  params.set('key', key);
  if (!params.has('language')) params.set('language', 'fr');

  const url = `https://maps.googleapis.com/maps/api/place/autocomplete/json?${params.toString()}`;

  try {
    const upstream = await fetch(url);
    const body = await upstream.text();
    res.status(upstream.status);
    res.setHeader('Content-Type', 'application/json; charset=utf-8');
    res.send(body);
  } catch (err) {
    res.status(502).json({
      status: 'UNKNOWN_ERROR',
      error_message: String(err?.message || err),
    });
  }
};
