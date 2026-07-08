import 'package:dreba_taxi_vtc/core/services/driver_penalty_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('DriverPenaltyService.buildCommissionRefundPolicy', () {
    test('rembourse 100% dans la fenêtre gratuite de 5 minutes', () {
      final policy = DriverPenaltyService.buildCommissionRefundPolicy(
        commission: 1000,
        minutesSinceAcceptance: 5,
      );

      expect(policy.refundedAmount, 1000);
      expect(policy.keptAmount, 0);
      expect(policy.retentionRateApplied, 0);
    });

    test('retient 10% après dépassement des 5 minutes', () {
      final policy = DriverPenaltyService.buildCommissionRefundPolicy(
        commission: 1000,
        minutesSinceAcceptance: 6,
      );

      expect(policy.refundedAmount, 900);
      expect(policy.keptAmount, 100);
      expect(policy.retentionRateApplied, 0.10);
    });

    test('ne retourne pas de retenue pour commission nulle', () {
      final policy = DriverPenaltyService.buildCommissionRefundPolicy(
        commission: 0,
        minutesSinceAcceptance: 20,
      );

      expect(policy.refundedAmount, 0);
      expect(policy.keptAmount, 0);
      expect(policy.retentionRateApplied, 0);
    });
  });
}
