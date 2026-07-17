import 'package:flutter_test/flutter_test.dart';
import 'package:dreba_taxi_vtc/core/services/ride_completion_service.dart';

void main() {
  group('RideCompletionResult', () {
    test('success result has success true and optional prices', () {
      final r = RideCompletionResult(
        success: true,
        finalPrice: 2500,
        driverEarnings: 2000,
      );
      expect(r.success, isTrue);
      expect(r.error, isNull);
      expect(r.finalPrice, 2500);
      expect(r.driverEarnings, 2000);
    });

    test('failure result has success false and error message', () {
      final r = RideCompletionResult(
        success: false,
        error: 'Solde portefeuille insuffisant',
      );
      expect(r.success, isFalse);
      expect(r.error, 'Solde portefeuille insuffisant');
      expect(r.finalPrice, isNull);
    });
  });

  group('paymentStatusForMethod', () {
    test('wallet is paid immediately', () {
      expect(RideCompletionService.paymentStatusForMethod('wallet'), 'paid');
    });

    test('cash starts pending then auto-confirmed on Terminer', () {
      expect(RideCompletionService.paymentStatusForMethod('cash'), 'pending');
    });

    test('nita and amana start pending then auto-confirmed on Terminer', () {
      expect(RideCompletionService.paymentStatusForMethod('nita'), 'pending');
      expect(RideCompletionService.paymentStatusForMethod('amana'), 'pending');
    });
  });

  group('requiresDriverPaymentConfirmation', () {
    test('cash nita amana are auto-confirmed when driver completes ride', () {
      expect(RideCompletionService.requiresDriverPaymentConfirmation('cash'),
          isTrue);
      expect(RideCompletionService.requiresDriverPaymentConfirmation('nita'),
          isTrue);
      expect(RideCompletionService.requiresDriverPaymentConfirmation('amana'),
          isTrue);
    });

    test('wallet does not need external confirmation', () {
      expect(RideCompletionService.requiresDriverPaymentConfirmation('wallet'),
          isFalse);
    });
  });
}
