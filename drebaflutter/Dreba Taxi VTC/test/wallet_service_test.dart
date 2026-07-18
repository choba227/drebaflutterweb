import 'package:flutter_test/flutter_test.dart';
import 'package:dreba_taxi_vtc/core/services/wallet_service.dart';

void main() {
  group('resolveClientPenaltyBillingMode', () {
    test('aucun frais si montant nul', () {
      expect(
        resolveClientPenaltyBillingMode(balance: 500, penaltyAmount: 0),
        ClientPenaltyBillingMode.none,
      );
    });

    test('débité du wallet si solde suffisant', () {
      expect(
        resolveClientPenaltyBillingMode(balance: 100, penaltyAmount: 100),
        ClientPenaltyBillingMode.walletDebit,
      );
      expect(
        resolveClientPenaltyBillingMode(balance: 500, penaltyAmount: 100),
        ClientPenaltyBillingMode.walletDebit,
      );
    });

    test('report outstanding si solde insuffisant', () {
      expect(
        resolveClientPenaltyBillingMode(balance: 99, penaltyAmount: 100),
        ClientPenaltyBillingMode.outstandingOnNextRide,
      );
      expect(
        resolveClientPenaltyBillingMode(balance: 0, penaltyAmount: 300),
        ClientPenaltyBillingMode.outstandingOnNextRide,
      );
    });
  });

  group('ClientCancellationPenaltyResult.userMessage', () {
    test('messages cohérents selon le mode', () {
      expect(
        const ClientCancellationPenaltyResult(
          amount: 0,
          billingMode: ClientPenaltyBillingMode.none,
        ).userMessage,
        'Aucune pénalité appliquée.',
      );
      expect(
        const ClientCancellationPenaltyResult(
          amount: 100,
          billingMode: ClientPenaltyBillingMode.walletDebit,
        ).userMessage,
        contains('portefeuille'),
      );
      expect(
        const ClientCancellationPenaltyResult(
          amount: 300,
          billingMode: ClientPenaltyBillingMode.outstandingOnNextRide,
        ).userMessage,
        contains('prochaine facture'),
      );
    });
  });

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

    group('planCommissionRefundRestore', () {
      test('restaure 100% sur le solde quand rien n\'a été pris sur retirable', () {
        final restore = WalletService.planCommissionRefundRestore(
          commissionDeducted: 1500,
          chargedFromWithdrawable: 0,
        );
        expect(restore.balanceToRestore, 1500);
        expect(restore.withdrawableToRestore, 0);
      });

      test('répartit balance et retirable selon le prélèvement initial', () {
        final restore = WalletService.planCommissionRefundRestore(
          commissionDeducted: 1000,
          chargedFromWithdrawable: 300,
        );
        expect(restore.balanceToRestore, 700);
        expect(restore.withdrawableToRestore, 300);
      });

      test('borne le retirable au montant de commission', () {
        final restore = WalletService.planCommissionRefundRestore(
          commissionDeducted: 500,
          chargedFromWithdrawable: 900,
        );
        expect(restore.balanceToRestore, 0);
        expect(restore.withdrawableToRestore, 500);
      });

      test('ne restaure rien si commission nulle', () {
        final restore = WalletService.planCommissionRefundRestore(
          commissionDeducted: 0,
          chargedFromWithdrawable: 100,
        );
        expect(restore.balanceToRestore, 0);
        expect(restore.withdrawableToRestore, 0);
      });
    });
  });
}
