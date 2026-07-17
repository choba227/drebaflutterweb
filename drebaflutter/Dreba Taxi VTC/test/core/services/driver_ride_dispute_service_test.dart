import 'package:flutter_test/flutter_test.dart';
import 'package:dreba_taxi_vtc/core/services/driver_ride_dispute_service.dart';

void main() {
  group('DriverRideDisputeService.disputeTypes', () {
    test('includes non-payment and useful VTC cases', () {
      final ids = DriverRideDisputeService.disputeTypes.map((t) => t.id).toSet();
      expect(ids, contains('non_payment'));
      expect(ids, contains('partial_payment'));
      expect(ids, contains('client_behavior'));
      expect(ids, contains('safety'));
      expect(ids, contains('wrong_address'));
      expect(ids, contains('no_show'));
      expect(ids, contains('fraud_suspicion'));
      expect(ids, contains('other'));
    });

    test('payment-related types reverse payment', () {
      final reverse = DriverRideDisputeService.disputeTypes
          .where((t) => t.reversesPayment)
          .map((t) => t.id)
          .toSet();
      expect(reverse, containsAll(['non_payment', 'partial_payment', 'fraud_suspicion']));
      expect(reverse, isNot(contains('client_behavior')));
    });
  });
}
