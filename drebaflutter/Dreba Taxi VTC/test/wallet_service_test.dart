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

    test('isServiceBlockedByDebt retourne true en dessous de -2000', () {
      expect(WalletService.isServiceBlockedByDebt(-2001), isTrue);
      expect(WalletService.isServiceBlockedByDebt(-3000), isTrue);
      expect(WalletService.isServiceBlockedByDebt(-5000), isTrue);
    });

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

    test('clientWalletLookupIds regroupe UID et téléphone 8 chiffres', () {
      final ids = WalletService.clientWalletLookupIds(
        clientId: 'firebaseUid123',
        phoneE164: '+22790123456',
      );
      expect(ids, contains('firebaseUid123'));
      expect(ids, contains('90123456'));
    });
  });
}
