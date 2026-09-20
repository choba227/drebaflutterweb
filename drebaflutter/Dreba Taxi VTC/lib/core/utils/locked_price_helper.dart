import '../models/booking_model.dart';
import '../services/pricing_service.dart';

/// Résolution du prix contractuel (devis verrouillé) vs recalcul live.
///
/// Le prix verrouillé concerne **uniquement la course**. Les montants à
/// régulariser (pénalités d'annulation) et le pourboire s'ajoutent à part
/// via [clientPayableTotal] — jamais fusionnés dans [contractPrice].
class LockedPriceHelper {
  LockedPriceHelper._();

  /// Total client = prix course verrouillé + régularisation + pourboire.
  static double clientPayableTotal({
    required double lockedRideFare,
    double outstandingAmount = 0,
    double tipAmount = 0,
  }) {
    final ride = lockedRideFare > 0 ? lockedRideFare : 0.0;
    final outstanding = outstandingAmount > 0 ? outstandingAmount : 0.0;
    final tip = tipAmount > 0 ? tipAmount : 0.0;
    return ride + outstanding + tip;
  }

  /// Prix à facturer au client pour la course : lockedPrice > quotedPrice > estimatedPrice.
  static double? contractPrice(Booking booking) {
    final locked = _readNum(booking.lockedPrice);
    if (locked != null && locked > 0) return locked;
    final quoted = _readNum(booking.quotedPrice);
    if (quoted != null && quoted > 0) return quoted;
    final estimated = booking.estimatedPrice;
    if (estimated != null && estimated > 0) return estimated;
    return null;
  }

  static double? _readNum(double? value) =>
      value != null && value > 0 ? value : null;

  /// Construit un résultat tarifaire à partir du prix contractuel (promo figée au devis).
  static Future<RidePriceResult> buildFromContractPrice({
    required Booking booking,
    required double contractPrice,
    required double actualDistanceKm,
    required int actualDurationMinutes,
  }) async {
    final config = await PricingService.getPricingConfig();
    final snapshot = booking.priceQuoteSnapshot ?? const <String, dynamic>{};
    final promoDiscount =
        (snapshot['promoDiscount'] as num?)?.toDouble() ?? 0.0;
    final promoActive = snapshot['promoActive'] == true ||
        booking.priceQuoteSnapshot?['promoActive'] == true;

    final category = PricingService.categoryFromBookingFields(
      taxiCategory: booking.taxiCategory,
      serviceType: booking.serviceType,
    );
    final commissionPercent = (snapshot['commissionPercent'] as num?)
            ?.toDouble() ??
        config.commissionPercentForCategory(category);
    final taxesPercent =
        config.taxesPercent.clamp(0.0, commissionPercent);
    final drebaPercent =
        (commissionPercent - taxesPercent).clamp(0.0, commissionPercent);
    final commissionTotal = contractPrice * (commissionPercent / 100);
    final taxesAmount = contractPrice * (taxesPercent / 100);
    final drebaAmount = contractPrice * (drebaPercent / 100);
    final driverEarnings = contractPrice - commissionTotal;

    return RidePriceResult(
      baseFare: (snapshot['baseFare'] as num?)?.toDouble() ?? 0,
      distanceKm: actualDistanceKm,
      durationMinutes: actualDurationMinutes,
      distanceAmount: (snapshot['distanceAmount'] as num?)?.toDouble() ?? 0,
      durationAmount: 0,
      subtotal: (snapshot['subtotal'] as num?)?.toDouble() ?? contractPrice,
      promoDiscount: promoDiscount,
      totalBeforeCommission: contractPrice,
      commissionPercent: commissionPercent,
      commissionTotal: commissionTotal,
      taxesPercent: taxesPercent,
      taxesAmount: taxesAmount,
      drebaPercent: drebaPercent,
      drebaAmount: drebaAmount,
      finalPrice: contractPrice,
      driverEarnings: driverEarnings,
      promoActive: promoActive,
    );
  }

  static Map<String, dynamic> snapshotFromPriceResult(RidePriceResult result) {
    return {
      'quotedAtMs': DateTime.now().millisecondsSinceEpoch,
      'baseFare': result.baseFare,
      'distanceAmount': result.distanceAmount,
      'subtotal': result.subtotal,
      'promoDiscount': result.promoDiscount,
      'promoActive': result.promoActive,
      'finalPrice': result.finalPrice,
      'commissionPercent': result.commissionPercent,
    };
  }
}
