import '../models/booking_model.dart';

/// Génère une dénomination simple et uniforme des courses
/// (client, chauffeur, admin).
class RideLabelHelper {
  static String shortReference(String? bookingId, {int length = 6}) {
    final compact = (bookingId ?? '')
        .replaceAll(RegExp(r'[^a-zA-Z0-9]'), '')
        .toUpperCase();
    if (compact.isEmpty) return '------';
    final max = length < 4 ? 4 : length;
    return compact.length <= max ? compact : compact.substring(0, max);
  }

  static String rideNameFromId(String? bookingId) {
    return 'Trajet ${shortReference(bookingId)}';
  }

  /// Affiche la référence type N°1-130125 si présente, sinon Trajet XY7KL2.
  static String rideNameFromBooking(Booking booking) {
    if (booking.referenceCode != null &&
        booking.referenceCode!.trim().isNotEmpty) {
      return 'Course ${booking.referenceCode}';
    }
    return rideNameFromId(booking.bookingId);
  }
}
