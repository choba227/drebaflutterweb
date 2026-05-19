/// Helper pour afficher les distances (mètres → "XXX m" ou "X,X km").
class DistanceFormatHelper {
  /// Formate une distance en mètres en chaîne lisible (m si < 1 km, sinon km).
  static String formatMeters(double meters) {
    if (meters < 1000) {
      return '${meters.round()} m';
    }
    return '${(meters / 1000).toStringAsFixed(1)} km';
  }
}
