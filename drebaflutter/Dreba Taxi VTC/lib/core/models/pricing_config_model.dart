import 'package:cloud_firestore/cloud_firestore.dart';

/// Configuration tarifaire DREBA - manipulable par l'admin.
/// Stockée dans Firestore: appSettings/pricing
/// Legacy uniquement pour compatibilité Firestore.
/// Le barème final est désormais défini dans PricingService.
class PricingConfig {
  /// Prise en charge legacy (FCFA) — défaut Simple
  final double baseFare;

  /// Prix au km (FCFA/km) — défaut / legacy Simple
  final double pricePerKm;

  /// Prix au km Simple (FCFA/km) — 150 F
  final double pricePerKmSimple;

  /// Prix au km Standard (FCFA/km) — 250 F
  final double pricePerKmStandard;

  /// Prix au km VIP (FCFA/km) — 600 F
  final double pricePerKmVip;

  /// Prix à la minute - desactive (0 FCFA/min)
  final double pricePerMinute;

  /// Commission totale plateforme (%) — legacy / fallback (VIP).
  final double commissionPercent;

  /// Commission Taxi Simple (%)
  final double commissionPercentSimple;

  /// Commission Taxi Standard (%)
  final double commissionPercentStandard;

  /// Commission Taxi VIP (%)
  final double commissionPercentVip;

  /// Part impôts/police (%)
  final double taxesPercent;

  /// Part DREBA (%)
  final double drebaPercent;

  /// Mode promo actif (réduction)
  final bool promoActive;

  /// Réduction promo (%)
  final double promoDiscountPercent;

  const PricingConfig({
    this.baseFare = 400.0,
    this.pricePerKm = 150.0,
    this.pricePerKmSimple = 150.0,
    this.pricePerKmStandard = 250.0,
    this.pricePerKmVip = 600.0,
    this.pricePerMinute = 0.0,
    this.commissionPercent = 20.0,
    this.commissionPercentSimple = 15.0,
    this.commissionPercentStandard = 15.0,
    this.commissionPercentVip = 20.0,
    this.taxesPercent = 5.0,
    this.drebaPercent = 15.0,
    this.promoActive = false,
    this.promoDiscountPercent = 0.0,
  });

  /// Prix au km selon la catégorie (simple 150 F, standard 250 F, vip 600 F)
  double pricePerKmForCategory(String category) {
    final c = (category).trim().toLowerCase();
    if (c == 'vip') return pricePerKmVip;
    if (c == 'standard') return pricePerKmStandard;
    return pricePerKmSimple; // simple
  }

  /// Commission (%) selon la catégorie :
  /// Simple / Standard → 15 %, VIP → 20 %.
  double commissionPercentForCategory(String? category) {
    final c = (category ?? '').trim().toLowerCase();
    if (c == 'vip') return commissionPercentVip;
    if (c == 'standard') return commissionPercentStandard;
    if (c == 'simple') return commissionPercentSimple;
    // Fallback legacy (souvent VIP / défaut admin).
    return commissionPercent;
  }

  factory PricingConfig.fromFirestore(Map<String, dynamic>? data) {
    if (data == null) return const PricingConfig();
    final defaultPerKm = (data['pricePerKm'] as num?)?.toDouble() ?? 150.0;
    final legacyCommission =
        (data['commissionPercent'] as num?)?.toDouble() ?? 20.0;
    return PricingConfig(
      baseFare: (data['baseFare'] as num?)?.toDouble() ?? 400.0,
      pricePerKm: defaultPerKm,
      pricePerKmSimple:
          (data['pricePerKmSimple'] as num?)?.toDouble() ?? 150.0,
      pricePerKmStandard:
          (data['pricePerKmStandard'] as num?)?.toDouble() ?? 250.0,
      pricePerKmVip: (data['pricePerKmVip'] as num?)?.toDouble() ?? 600.0,
      pricePerMinute: (data['pricePerMinute'] as num?)?.toDouble() ?? 0.0,
      commissionPercent: legacyCommission,
      commissionPercentSimple:
          (data['commissionPercentSimple'] as num?)?.toDouble() ?? 15.0,
      commissionPercentStandard:
          (data['commissionPercentStandard'] as num?)?.toDouble() ?? 15.0,
      commissionPercentVip:
          (data['commissionPercentVip'] as num?)?.toDouble() ??
              legacyCommission,
      taxesPercent: (data['taxesPercent'] as num?)?.toDouble() ?? 5.0,
      drebaPercent: (data['drebaPercent'] as num?)?.toDouble() ?? 15.0,
      promoActive: data['promoActive'] as bool? ?? false,
      promoDiscountPercent:
          (data['promoDiscountPercent'] as num?)?.toDouble() ?? 0.0,
    );
  }

  Map<String, dynamic> toFirestore() => {
        'baseFare': baseFare,
        'pricePerKm': pricePerKm,
        'pricePerKmSimple': pricePerKmSimple,
        'pricePerKmStandard': pricePerKmStandard,
        'pricePerKmVip': pricePerKmVip,
        'pricePerMinute': pricePerMinute,
        'commissionPercent': commissionPercent,
        'commissionPercentSimple': commissionPercentSimple,
        'commissionPercentStandard': commissionPercentStandard,
        'commissionPercentVip': commissionPercentVip,
        'taxesPercent': taxesPercent,
        'drebaPercent': drebaPercent,
        'promoActive': promoActive,
        'promoDiscountPercent': promoDiscountPercent,
        'updatedAt': FieldValue.serverTimestamp(),
      };
}
