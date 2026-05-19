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
}
