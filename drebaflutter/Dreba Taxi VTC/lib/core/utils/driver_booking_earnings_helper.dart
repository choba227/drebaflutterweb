import '../models/booking_model.dart';
import '../services/pricing_service.dart';

/// Montants chauffeur : brut course (TTC client) vs net (après commission Dréba).
enum DriverEarningsPeriod { all, today, week, month }

class DriverBookingEarningsHelper {
  DriverBookingEarningsHelper._();

  /// Montant digital à créditer.
  /// Commission déjà prélevée à l'acceptation → tarif brut + pourboire.
  /// Sinon → net + pourboire. Le pourboire n'est pas commissionné deux fois.
  static double digitalDriverPayout({
    required double rideFare,
    required double netDriverEarnings,
    required double tip,
    required bool commissionAlreadyCharged,
  }) {
    final safeFare = rideFare.isFinite && rideFare > 0 ? rideFare : 0.0;
    final safeNet = netDriverEarnings.isFinite && netDriverEarnings > 0
        ? netDriverEarnings
        : 0.0;
    final safeTip = tip.isFinite && tip > 0 ? tip : 0.0;
    if (commissionAlreadyCharged) return safeFare + safeTip;
    return safeNet + safeTip;
  }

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
    return PricingService.commissionOnAmountForCategorySync(
      gross,
      PricingService.categoryFromBookingFields(
        taxiCategory: booking.taxiCategory,
        serviceType: booking.serviceType,
      ),
    );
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
    final category = PricingService.categoryFromBookingFields(
      taxiCategory: booking.taxiCategory,
      serviceType: booking.serviceType,
    );
    final pct = commissionPercent ??
        PricingService.commissionPercentForCategory(category);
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

  static DateTime? completionDate(Booking booking) {
    return booking.updatedAt ?? booking.createdAt;
  }

  /// Inclut les courses terminées et annulées pour les stats / listes Activité.
  /// Les revenus nets restent calculés uniquement sur les courses terminées.
  static bool isInPeriod(Booking booking, DriverEarningsPeriod period) {
    if (booking.status != 'completed' && booking.status != 'cancelled') {
      return false;
    }
    if (period == DriverEarningsPeriod.all) return true;
    final date = completionDate(booking);
    if (date == null) return false;
    final now = DateTime.now();
    switch (period) {
      case DriverEarningsPeriod.all:
        return true;
      case DriverEarningsPeriod.today:
        return date.year == now.year &&
            date.month == now.month &&
            date.day == now.day;
      case DriverEarningsPeriod.week:
        final start = DateTime(now.year, now.month, now.day)
            .subtract(Duration(days: now.weekday - 1));
        return !date.isBefore(start);
      case DriverEarningsPeriod.month:
        return date.year == now.year && date.month == now.month;
    }
  }

  static double sumNetEarningsForPeriod(
    Iterable<Booking> bookings,
    DriverEarningsPeriod period,
  ) {
    return sumNetEarnings(
      bookings.where((b) => isInPeriod(b, period) && b.status == 'completed'),
    );
  }

  static String periodLabel(DriverEarningsPeriod period) {
    switch (period) {
      case DriverEarningsPeriod.all:
        return 'Total';
      case DriverEarningsPeriod.today:
        return 'Aujourd\'hui';
      case DriverEarningsPeriod.week:
        return 'Cette semaine';
      case DriverEarningsPeriod.month:
        return 'Ce mois';
    }
  }
}
