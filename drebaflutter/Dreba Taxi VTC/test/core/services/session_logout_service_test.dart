import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:dreba_taxi_vtc/core/services/session_logout_service.dart';
import 'package:dreba_taxi_vtc/core/services/session_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({
      'dreba_client_phone_e164': '+22787776776',
      'dreba_client_id': 'client123',
      'dreba_driver_id': 'driver456',
    });
  });

  test('logout clears client and driver sessions', () async {
    expect(await SessionService.hasClientSession(), isTrue);
    expect(await SessionService.getDriverId(), 'driver456');

    await SessionLogoutService.logout();

    expect(await SessionService.hasClientSession(), isFalse);
    expect(await SessionService.getDriverId(), isNull);
  });
}
