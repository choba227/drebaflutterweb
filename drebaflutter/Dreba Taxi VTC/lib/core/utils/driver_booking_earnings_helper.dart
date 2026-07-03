import '../models/booking_model.dart';
import '../services/pricing_service.dart';

/// Montants chauffeur : brut course (TTC client) vs net (après commission Dréba).
class DriverBookingEarningsHelper {
  DriverBookingEarningsHelper._();

  /// Montant TTC de la course (ce que paie le client).
  static double? grossFare(Booking booking) {
    final price =
        booking.finalPrice ?? booking.lockedPrice ?? booking.estimatedPrice;
    if (price == null || price <= 0) return null;
    return price;
  }

  /// Commission Dréba prélevée (ou estimée si course terminée sans champ).
  static double commission(Booking booking) {
    final gross = grossFare(booking);
    if (gross == null) return 0;
    final deducted = booking.commissionDeducted;
    if (deducted != null && deducted > 0) return deducted;
    if (booking.status != 'completed') return 0;
    return PricingService.commissionOnAmountSync(gross);
  }

  /// Gain net chauffeur (brut − commission).
  static double? netEarnings(Booking booking) {
    if (booking.status != 'completed') return null;
    final gross = grossFare(booking);
    if (gross == null) return null;
    return gross - commission(booking);
  }

  /// Net estimé (demande en attente / avant clôture).
  static double? estimatedNetEarnings(
    Booking booking, {
    double? commissionPercent,
  }) {
    final gross = grossFare(booking);
    if (gross == null) return null;
    if (booking.status == 'completed') {
      return netEarnings(booking) ?? gross - commission(booking);
    }
    final pct = commissionPercent ?? PricingService.commissionPercentCached;
    final comm = (booking.commissionDeducted != null &&
            booking.commissionDeducted! > 0)
        ? booking.commissionDeducted!
        : PricingService.commissionOnAmountWithPercent(gross, pct);
    return gross - comm;
  }

  static double sumNetEarnings(Iterable<Booking> completedBookings) {
    return completedBookings.fold<double>(
      0.0,
      (sum, b) => sum + (netEarnings(b) ?? 0),
    );
  }
}
