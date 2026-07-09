import 'package:flutter_test/flutter_test.dart';
import 'package:dreba_taxi_vtc/core/services/wallet_service.dart';

void main() {
  group('WalletService', () {
    test('debtLimitFCFA vaut 2000', () {
      expect(WalletService.debtLimitFCFA, 2000.0);
    });

    test('isServiceBlockedByDebt retourne false au-dessus du seuil', () {
      expect(WalletService.isServiceBlockedByDebt(0), isFalse);
      expect(WalletService.isServiceBlockedByDebt(1000), isFalse);
      expect(WalletService.isServiceBlockedByDebt(-1999), isFalse);
      expect(WalletService.isServiceBlockedByDebt(-2000), isFalse);
    });

    test(
      'isServiceBlockedByDebt reste false (legacy, remplacé par outstanding)',
      () {
        expect(WalletService.isServiceBlockedByDebt(-2001), isFalse);
        expect(WalletService.isServiceBlockedByDebt(-3000), isFalse);
        expect(WalletService.isServiceBlockedByDebt(-5000), isFalse);
      },
    );

    test('debtLimitFCFA est strictement positif', () {
      expect(WalletService.debtLimitFCFA, greaterThan(0));
    });

    test('minBalanceToOperateFCFA vaut 2000 par défaut', () {
      expect(WalletService.minBalanceToOperateFCFA, 2000.0);
      expect(WalletService.defaultMinBalanceToOperateFCFA, 2000.0);
    });

    test('canOperateWithBalance exige 2000 FCFA minimum', () {
      expect(WalletService.canOperateWithBalance(1999), isFalse);
      expect(WalletService.canOperateWithBalance(2000), isTrue);
      expect(WalletService.canOperateWithBalance(5000), isTrue);
    });

    test('canonicalClientWalletId préfère l\'UID session', () {
      expect(
        WalletService.canonicalClientWalletId(
          clientId: 'firebaseUid123',
          phoneE164: '+22790123456',
        ),
        'firebaseUid123',
      );
    });

    test('canonicalClientWalletId retombe sur le téléphone', () {
      expect(
        WalletService.canonicalClientWalletId(phoneE164: '+22790123456'),
        '90123456',
      );
    });

    test('driverWalletLookupIds inclut UID et téléphone normalisé', () {
      expect(
        WalletService.driverWalletLookupIds(
          driverId: 'driver_uid_1',
          phoneE164: '+227 90 12 34 56',
        ),
        {'driver_uid_1', '90123456'},
      );
    });

    test('canonicalDriverWalletId préfère driverId session', () {
      expect(
        WalletService.canonicalDriverWalletId(
          driverId: 'driver_uid_1',
          phoneE164: '+22790123456',
        ),
        'driver_uid_1',
      );
    });
  });
}
