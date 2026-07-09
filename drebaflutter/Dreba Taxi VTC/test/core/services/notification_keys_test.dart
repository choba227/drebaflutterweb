import 'package:dreba_taxi_vtc/core/services/firestore_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Notification key resolution', () {
    test('normalizePhoneNotificationKey normalise en E.164 Niger', () {
      expect(
        FirestoreService.normalizePhoneNotificationKey('90 12 34 56'),
        '+22790123456',
      );
      expect(
        FirestoreService.normalizePhoneNotificationKey('+227 90 12 34 56'),
        '+22790123456',
      );
    });

    test(
      'notificationLookupKeysForClient inclut phone + phone8 + clientId',
      () {
        final keys = FirestoreService.notificationLookupKeysForClient(
          clientPhoneE164: '+227 90 12 34 56',
          clientId: 'client_uid_42',
        );
        expect(keys, {'+22790123456', '90123456', 'client_uid_42'});
      },
    );

    test('notificationLookupKeysForDriver inclut driverId et alias phone8', () {
      final keys = FirestoreService.notificationLookupKeysForDriver(
        driverId: 'driver_uid_9',
        driverPhoneE164: '+227 99 88 77 66',
      );
      expect(keys, {'driver_uid_9', '+22799887766', '99887766'});
    });
  });
}
