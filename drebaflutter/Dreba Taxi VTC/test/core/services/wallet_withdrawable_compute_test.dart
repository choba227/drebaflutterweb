import 'package:dreba_taxi_vtc/core/services/wallet_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('WalletService.computeWithdrawableFromTransactions', () {
    test('additionne uniquement les gains éligibles au retrait', () {
      final computed = WalletService.computeWithdrawableFromTransactions([
        {'type': 'ride_credit', 'amount': 3000, 'paymentMethod': 'wallet'},
        {
          'type': 'ride_credit',
          'amount': 2000,
          'withdrawalEligible': true,
          'paymentMethod': 'nita',
        },
        {
          'type': 'ride_credit',
          'amount': 1200,
          'withdrawalEligible': false,
          'paymentMethod': 'cash',
        },
      ]);

      expect(computed, 5000);
    });

    test('déduit retraits et commissions utilisées', () {
      final computed = WalletService.computeWithdrawableFromTransactions([
        {'type': 'ride_credit', 'amount': 7000, 'paymentMethod': 'wallet'},
        {'type': 'withdrawal', 'amount': 1500},
        {'type': 'commission', 'withdrawableUsed': 500},
        {'type': 'withdrawal_cancel', 'amount': 300},
      ]);

      expect(computed, 5300);
    });

    test('déduit aussi les retraits pending (hold anti double demande)', () {
      final computed = WalletService.computeWithdrawableFromTransactions([
        {'type': 'ride_credit', 'amount': 5000, 'paymentMethod': 'wallet'},
        {'type': 'withdrawal', 'amount': 2000, 'status': 'pending'},
        {'type': 'withdrawal', 'amount': 1000, 'status': 'cancelled'},
      ]);

      expect(computed, 3000);
    });

    test('ignore les ride_credit inversés', () {
      final computed = WalletService.computeWithdrawableFromTransactions([
        {
          'type': 'ride_credit',
          'amount': 4000,
          'paymentMethod': 'wallet',
          'reversed': true,
        },
        {'type': 'ride_credit', 'amount': 1500, 'paymentMethod': 'nita'},
      ]);

      expect(computed, 1500);
    });

    test('compte aussi les courses NITA/AMANA confirmées', () {
      final computed = WalletService.computeWithdrawableFromTransactions([
        {'type': 'ride_credit', 'amount': 2500, 'paymentMethod': 'nita'},
        {'type': 'ride_credit', 'amount': 1500, 'paymentMethod': 'amana'},
      ]);

      expect(computed, 4000);
    });
    test('ne retourne jamais un montant négatif', () {
      final computed = WalletService.computeWithdrawableFromTransactions([
        {'type': 'withdrawal', 'amount': 4000},
      ]);

      expect(computed, 0);
    });
  });
}
