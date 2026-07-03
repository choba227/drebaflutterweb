import '../models/booking_model.dart';

/// Normalise distance/durée stockées en Firestore.
/// Convention : distance en **km**, durée en **minutes** (flux réservation actuel).
/// Compat legacy : valeurs > 500 traitées comme mètres, > 300 comme secondes.
class BookingEstimateHelper {
  BookingEstimateHelper._();

  static const double _legacyMetersThreshold = 500;
  static const int _legacySecondsThreshold = 300;

  static double? distanceKmFromStored(double? stored) {
    if (stored == null) return null;
    if (stored > _legacyMetersThreshold) return stored / 1000;
    return stored;
  }

  static int? durationMinutesFromStored(int? stored) {
    if (stored == null) return null;
    if (stored > _legacySecondsThreshold) return (stored / 60).round();
    return stored;
  }

  static double distanceKmForCompletion(
    Booking booking, {
    double fallbackKm = 1.0,
    double? routeDistanceKm,
  }) {
    if (routeDistanceKm != null && routeDistanceKm > 0) return routeDistanceKm;
    return distanceKmFromStored(booking.estimatedDistance) ?? fallbackKm;
  }

  static int durationMinutesForCompletion(
    Booking booking, {
    int fallbackMin = 5,
  }) {
    if (booking.rideStartedAt != null) {
      return DateTime.now()
          .difference(booking.rideStartedAt!)
          .inMinutes
          .clamp(1, 24 * 60);
    }
    return durationMinutesFromStored(booking.estimatedDuration) ?? fallbackMin;
  }

  static String formatDistanceLabel(double? stored) {
    final km = distanceKmFromStored(stored);
    if (km == null) return '--';
    return '${km.toStringAsFixed(1)} km';
  }

  static String formatDurationLabel(int? stored) {
    final min = durationMinutesFromStored(stored);
    if (min == null) return '--';
    return '$min min';
  }
}
