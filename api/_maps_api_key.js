/**
 * Clé Maps publique (alignée sur GoogleMapsConfig.apiKey côté Flutter).
 * Utilisée en secours si GOOGLE_MAPS_API_KEY n'est pas définie sur Vercel.
 */
module.exports =
  process.env.GOOGLE_MAPS_API_KEY ||
  process.env.GOOGLE_MAPS_SERVER_KEY ||
  'AIzaSyDEtdjGN2Qe9xxVZZjZBTdWdhp_o6-jedU';
