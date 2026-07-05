/// Configuration produit / croissance (Firestore appSettings/growth).
class GrowthConfig {
  final double driverMinBalanceFcfa;
  final int clientFreeCancelMinutes;
  final double clientCancelPenaltyFcfa;
  final double clientArrivedCancelPenaltyFcfa;
  final String experimentVariant;

  const GrowthConfig({
    this.driverMinBalanceFcfa = 2000,
    this.clientFreeCancelMinutes = 5,
    this.clientCancelPenaltyFcfa = 100,
    this.clientArrivedCancelPenaltyFcfa = 300,
    this.experimentVariant = 'control',
  });

  factory GrowthConfig.fromMap(Map<String, dynamic>? data) {
    if (data == null) return const GrowthConfig();
    return GrowthConfig(
      driverMinBalanceFcfa:
          (data['driverMinBalanceFcfa'] as num?)?.toDouble() ?? 2000,
      clientFreeCancelMinutes:
          (data['clientFreeCancelMinutes'] as num?)?.toInt() ?? 5,
      clientCancelPenaltyFcfa:
          (data['clientCancelPenaltyFcfa'] as num?)?.toDouble() ?? 100,
      clientArrivedCancelPenaltyFcfa:
          (data['clientArrivedCancelPenaltyFcfa'] as num?)?.toDouble() ?? 300,
      experimentVariant: data['experimentVariant']?.toString() ?? 'control',
    );
  }
}
