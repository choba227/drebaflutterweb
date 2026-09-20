import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart' show debugPrint;

import '../models/pricing_config_model.dart';
import '../utils/price_rounding_helper.dart';

/// Service de tarification DREBA.
/// Barème (mode seul uniquement):
/// - Simple: 900 + 300/km
/// - Standard: 1500 + 600/km
/// - VIP: 3000 + 1500/km
/// Distance facturée: palier 0.5 km, minimum 1 km (ex: 1.2 => 1.5, 1.51 => 2.0)
/// Majorations:
/// - Nuit (00h-05h): +30%
/// - Aéroport: +1000 FCFA
/// Commission:
/// - Taxi Simple / Standard: 15%
/// - Taxi VIP: 20% (5% impôts/police + 15% DREBA)
/// Mode promo manipulable par l'admin.
class PricingService {
  static const String _pricingDocPath = 'appSettings/pricing';
  static const double _minimumBillableKm = 1.0;
  static const double _billableKmStep = 0.5;
  static const double _nightSurchargeSoloPercent = 30.0;
  static const double _soloMultiplier = 2.0;
  static const double _airportSurcharge = 1000.0;
  static const double defaultCommissionPercentSimple = 15.0;
  static const double defaultCommissionPercentStandard = 15.0;
  static const double defaultCommissionPercentVip = 20.0;

  static PricingConfig _cachedConfig = const PricingConfig();
  static DateTime? _cacheTime;
  static const Duration _cacheDuration = Duration(minutes: 5);

  /// Récupère la config tarifaire (avec cache)
  static Future<PricingConfig> getPricingConfig() async {
    if (_cacheTime != null &&
        DateTime.now().difference(_cacheTime!) < _cacheDuration) {
      return _cachedConfig;
    }
    try {
      final doc = await FirebaseFirestore.instance.doc(_pricingDocPath).get();
      if (doc.exists && doc.data() != null) {
        _cachedConfig = PricingConfig.fromFirestore(doc.data());
      }
      _cacheTime = DateTime.now();
    } catch (e) {
      debugPrint('PricingService: erreur chargement config: $e');
    }
    return _cachedConfig;
  }

  /// Invalide le cache (après mise à jour admin)
  static void invalidateCache() {
    _cacheTime = null;
  }

  static bool _isNightWindow(DateTime dateTime) {
    final hour = dateTime.hour;
    return hour >= 0 && hour < 5;
  }

  /// Détection simple d'un trajet aéroport via les adresses.
  static bool isAirportRideFromAddresses({
    String? pickupAddress,
    String? destinationAddress,
  }) {
    final full =
        '${pickupAddress ?? ''} ${destinationAddress ?? ''}'.toLowerCase();
    return full.contains('aeroport') ||
        full.contains('aéroport') ||
        full.contains('airport') ||
        full.contains('hamani diori');
  }

  /// Arrondi distance facturée:
  /// 0-0.9 => 1 km ; 1.01-1.49 => 1.5 km ; 1.51-1.9 => 2 km ; etc.
  static double _billableDistanceKm(double distanceKm) {
    final safe = distanceKm.isNaN || distanceKm.isInfinite || distanceKm < 0
        ? 0.0
        : distanceKm;
    final stepped = (safe / _billableKmStep).ceil() * _billableKmStep;
    return stepped < _minimumBillableKm ? _minimumBillableKm : stepped;
  }

  static double _baseFareForCategory(String category) {
    final c = category.trim().toLowerCase();
    if (c == 'vip') return 1000.0;
    if (c == 'standard') return 500.0;
    return 300.0; // simple
  }

  static double _pricePerKmForCategory(String category) {
    final c = category.trim().toLowerCase();
    if (c == 'vip') return 500.0;
    if (c == 'standard') return 200.0;
    return 100.0; // simple
  }

  /// Normalise une catégorie taxi (simple / standard / vip).
  static String normalizeServiceCategory(String? category) {
    final c = (category ?? '').trim().toLowerCase();
    if (c == 'vip') return 'vip';
    if (c == 'standard') return 'standard';
    if (c == 'simple') return 'simple';
    return 'simple';
  }

  /// Catégorie effective d'une réservation (taxiCategory > serviceType).
  static String categoryFromBookingFields({
    String? taxiCategory,
    String? serviceType,
  }) {
    return normalizeServiceCategory(taxiCategory ?? serviceType);
  }

  /// Pourcentage de commission pour une catégorie (cache / défauts).
  static double commissionPercentForCategory(String? category) {
    return _cachedConfig.commissionPercentForCategory(
      normalizeServiceCategory(category),
    );
  }

  /// Calcule le prix d'une course
  /// [distanceKm] distance réelle en km
  /// [durationMinutes] conservé pour compatibilité (non facturé)
  /// [serviceCategory] simple/standard/vip
  /// [rideMode] conservé pour compatibilité historique (toujours solo)
  /// [isAirportTrip] applique +1000 FCFA
  /// [rideDateTime] utilisé pour la majoration nuit (normal 00h-06h, solo 00h-05h)
  static Future<RidePriceResult> calculatePrice({
    required double distanceKm,
    required int durationMinutes,
    String serviceCategory = 'standard',
    String rideMode = 'solo',
    bool isAirportTrip = false,
    DateTime? rideDateTime,
  }) async {
    // Paramètre conservé pour rétrocompatibilité des appels existants.
    final _ = rideMode;
    final config = await getPricingConfig();
    final category = normalizeServiceCategory(serviceCategory);
    final modeMultiplier = _soloMultiplier;
    final baseFare = _baseFareForCategory(category) * modeMultiplier;
    final pricePerKm = _pricePerKmForCategory(category) * modeMultiplier;
    final billableDistanceKm = _billableDistanceKm(distanceKm);
    final distanceAmount = billableDistanceKm * pricePerKm;

    double subtotal = baseFare + distanceAmount;

    final dateToUse = rideDateTime ?? DateTime.now();
    if (_isNightWindow(dateToUse)) {
      subtotal = subtotal * (1 + (_nightSurchargeSoloPercent / 100));
    }
    if (isAirportTrip) {
      subtotal += _airportSurcharge;
    }

    if (subtotal < 0) subtotal = 0;

    double discount = 0.0;
    if (config.promoActive && config.promoDiscountPercent > 0) {
      discount = subtotal * (config.promoDiscountPercent / 100);
    }
    final totalAfterPromo = subtotal - discount;

    final commissionPercent = config.commissionPercentForCategory(category);
    // Répartition impôts / DREBA cohérente avec le taux de la catégorie.
    final taxesPercent = config.taxesPercent.clamp(0.0, commissionPercent);
    final drebaPercent = (commissionPercent - taxesPercent).clamp(
      0.0,
      commissionPercent,
    );
    final commissionTotal = totalAfterPromo * (commissionPercent / 100);
    final taxesAmount = totalAfterPromo * (taxesPercent / 100);
    final drebaAmount = totalAfterPromo * (drebaPercent / 100);
    final driverEarnings = totalAfterPromo - commissionTotal;

    final roundedFinalPrice =
        PriceRoundingHelper.roundRidePrice(totalAfterPromo);
    final roundedDriverEarnings =
        PriceRoundingHelper.roundRidePrice(driverEarnings);

    return RidePriceResult(
      baseFare: baseFare,
      distanceKm: billableDistanceKm,
      durationMinutes: durationMinutes,
      distanceAmount: PriceRoundingHelper.roundRidePrice(distanceAmount),
      durationAmount: 0,
      subtotal: PriceRoundingHelper.roundRidePrice(subtotal),
      promoDiscount: discount,
      totalBeforeCommission: roundedFinalPrice,
      commissionPercent: commissionPercent,
      commissionTotal: commissionTotal,
      taxesPercent: taxesPercent,
      taxesAmount: taxesAmount,
      drebaPercent: drebaPercent,
      drebaAmount: drebaAmount,
      finalPrice: roundedFinalPrice,
      driverEarnings: roundedDriverEarnings,
      promoActive: config.promoActive,
    );
  }

  /// Calcule la commission sur un montant.
  /// [serviceCategory] simple/standard/vip — défaut simple (15 %).
  static Future<double> calculateCommission(
    double ridePrice, {
    String? serviceCategory,
  }) async {
    final config = await getPricingConfig();
    final percent = serviceCategory != null
        ? config.commissionPercentForCategory(
            normalizeServiceCategory(serviceCategory),
          )
        : config.commissionPercentSimple;
    return commissionOnAmountWithPercent(ridePrice, percent);
  }

  /// Pourcentage de commission depuis le cache (défaut VIP 20 % si config non chargée).
  static double get commissionPercentCached => _cachedConfig.commissionPercent;

  /// Commission sur un montant avec le % courant (cache / défaut VIP).
  /// Préférer [commissionOnAmountForCategorySync] quand la catégorie est connue.
  static double commissionOnAmountSync(double amount) {
    return commissionOnAmountWithPercent(amount, commissionPercentCached);
  }

  /// Commission sync selon la catégorie taxi.
  static double commissionOnAmountForCategorySync(
    double amount,
    String? serviceCategory,
  ) {
    return commissionOnAmountWithPercent(
      amount,
      commissionPercentForCategory(serviceCategory),
    );
  }

  static double commissionOnAmountWithPercent(
    double amount,
    double commissionPercent,
  ) {
    if (amount <= 0 || commissionPercent <= 0) return 0.0;
    return amount * (commissionPercent / 100);
  }
}

/// Résultat détaillé du calcul de prix
class RidePriceResult {
  final double baseFare;
  final double distanceKm;
  final int durationMinutes;
  final double distanceAmount;
  final double durationAmount;
  final double subtotal;
  final double promoDiscount;
  final double totalBeforeCommission;
  final double commissionPercent;
  final double commissionTotal;
  final double taxesPercent;
  final double taxesAmount;
  final double drebaPercent;
  final double drebaAmount;
  final double finalPrice;
  final double driverEarnings;
  final bool promoActive;

  RidePriceResult({
    required this.baseFare,
    required this.distanceKm,
    required this.durationMinutes,
    required this.distanceAmount,
    required this.durationAmount,
    required this.subtotal,
    required this.promoDiscount,
    required this.totalBeforeCommission,
    required this.commissionPercent,
    required this.commissionTotal,
    required this.taxesPercent,
    required this.taxesAmount,
    required this.drebaPercent,
    required this.drebaAmount,
    required this.finalPrice,
    required this.driverEarnings,
    required this.promoActive,
  });

  Map<String, dynamic> toMap() => {
        'baseFare': baseFare,
        'distanceKm': distanceKm,
        'durationMinutes': durationMinutes,
        'distanceAmount': distanceAmount,
        'durationAmount': durationAmount,
        'subtotal': subtotal,
        'promoDiscount': promoDiscount,
        'totalBeforeCommission': totalBeforeCommission,
        'commissionPercent': commissionPercent,
        'commissionTotal': commissionTotal,
        'taxesPercent': taxesPercent,
        'taxesAmount': taxesAmount,
        'drebaPercent': drebaPercent,
        'drebaAmount': drebaAmount,
        'finalPrice': finalPrice,
        'driverEarnings': driverEarnings,
        'promoActive': promoActive,
      };
}
