/**
 * Proxy Directions API (évite CORS côté navigateur).
 * Variable Vercel : GOOGLE_MAPS_API_KEY (ou GOOGLE_MAPS_SERVER_KEY).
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

  const key =
    process.env.GOOGLE_MAPS_API_KEY ||
    process.env.GOOGLE_MAPS_SERVER_KEY ||
    '';
  if (!key) {
    res.status(500).json({
      status: 'REQUEST_DENIED',
      error_message: 'GOOGLE_MAPS_API_KEY manquant sur Vercel',
    });
    return;
  }

  const params = new URLSearchParams(req.query);
  params.set('key', key);
  if (!params.has('language')) params.set('language', 'fr');
  if (!params.has('region')) params.set('region', 'ne');

  const url = `https://maps.googleapis.com/maps/api/directions/json?${params.toString()}`;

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
