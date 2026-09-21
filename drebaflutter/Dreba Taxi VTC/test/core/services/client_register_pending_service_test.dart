import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:dreba_taxi_vtc/core/services/client_register_pending_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('markPending normalise le numéro sur 8 chiffres', () async {
    await ClientRegisterPendingService.markPending('+227 96 12 34 56');
    expect(await ClientRegisterPendingService.peekPendingPhone8(), '96123456');
  });

  test('isPendingFor accepte le même numéro en E.164', () async {
    await ClientRegisterPendingService.markPending('96123456');
    expect(
      await ClientRegisterPendingService.isPendingFor(
        sessionPhoneE164: '+22796123456',
        clientId: '96123456',
      ),
      isTrue,
    );
  });

  test('isPendingFor refuse un autre compte', () async {
    await ClientRegisterPendingService.markPending('96123456');
    expect(
      await ClientRegisterPendingService.isPendingFor(
        sessionPhoneE164: '+22787000000',
        clientId: '87000000',
      ),
      isFalse,
    );
  });

  test('clearPending efface le marqueur', () async {
    await ClientRegisterPendingService.markPending('96123456');
    await ClientRegisterPendingService.clearPending();
    expect(await ClientRegisterPendingService.peekPendingPhone8(), isNull);
    expect(
      await ClientRegisterPendingService.isPendingFor(
        sessionPhoneE164: '+22796123456',
      ),
      isFalse,
    );
  });

  test('markPending ignore un numéro trop court', () async {
    await ClientRegisterPendingService.markPending('123');
    expect(await ClientRegisterPendingService.peekPendingPhone8(), isNull);
  });
}
