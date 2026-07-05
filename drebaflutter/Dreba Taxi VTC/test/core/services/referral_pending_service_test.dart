import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:dreba_taxi_vtc/core/services/referral_pending_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('savePendingCode normalise en majuscules', () async {
    await ReferralPendingService.savePendingCode('dre123abc');
    expect(await ReferralPendingService.peekPendingCode(), 'DRE123ABC');
  });

  test('consumePendingCode lit puis efface', () async {
    await ReferralPendingService.savePendingCode('DRE999999');
    expect(await ReferralPendingService.consumePendingCode(), 'DRE999999');
    expect(await ReferralPendingService.peekPendingCode(), isNull);
  });

  test('savePendingCode ignore les chaînes vides', () async {
    await ReferralPendingService.savePendingCode('   ');
    expect(await ReferralPendingService.peekPendingCode(), isNull);
  });
}
