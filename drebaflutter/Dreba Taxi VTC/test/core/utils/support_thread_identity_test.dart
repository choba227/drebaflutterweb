import 'package:dreba_taxi_vtc/core/utils/support_thread_identity.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('SupportThreadIdentity', () {
    test('chauffeur : threadId = driverId', () {
      final id = SupportThreadIdentity.resolve(
        driverId: 'drv_42',
        driverName: 'Amina',
        driverPhone: '+22790123456',
        clientId: 'cli_1',
        clientPhone: '+22799887766',
      );
      expect(id, isNotNull);
      expect(id!.threadId, 'drv_42');
      expect(id.userRole, 'driver');
      expect(id.userName, 'Amina');
      expect(id.userPhone, '+22790123456');
      expect(id.driverId, 'drv_42');
      expect(id.clientId, isNull);
    });

    test('client : threadId = téléphone (compatibilité)', () {
      final id = SupportThreadIdentity.resolve(
        clientId: 'cli_9',
        clientName: 'Idrissa',
        clientPhone: '+22790111111',
      );
      expect(id!.threadId, '+22790111111');
      expect(id.userRole, 'client');
      expect(id.clientId, 'cli_9');
      expect(id.userName, 'Idrissa');
    });

    test('client OAuth sans téléphone : threadId = clientId', () {
      final id = SupportThreadIdentity.resolve(clientId: 'google_uid');
      expect(id!.threadId, 'google_uid');
      expect(id.userRole, 'client');
    });

    test('aucune session → null', () {
      expect(SupportThreadIdentity.resolve(), isNull);
    });
  });
}
