/// Utilitaire d'arrondi des prix de course Dréba.
/// Arrondit toujours au multiple de 50 FCFA supérieur le plus proche.
/// Exemples : 1398 → 1400, 5430 → 5450, 2100 → 2100
class PriceRoundingHelper {
  PriceRoundingHelper._();

  /// Pas d'arrondi : 50 FCFA
  static const int ridePriceStep = 50;

  /// Arrondit un prix de course au multiple de 50 FCFA le plus proche.
  /// - 1398 → 1400
  /// - 5430 → 5450
  /// - 2100 → 2100
  static double roundRidePrice(double price) {
    if (price.isNaN || price.isInfinite || price < 0) return 0;
    final rounded = (price / ridePriceStep).round() * ridePriceStep;
    return rounded.toDouble();
  }

  /// Arrondit et retourne un int (pour affichage sans décimales).
  static int roundRidePriceAsInt(double price) {
    return roundRidePrice(price).round();
  }
}
