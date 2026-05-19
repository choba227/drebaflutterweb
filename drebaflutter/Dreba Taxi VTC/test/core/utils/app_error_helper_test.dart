import 'package:flutter_test/flutter_test.dart';
import 'package:dreba_taxi_vtc/core/utils/app_error_helper.dart';

void main() {
  group('AppErrorHelper.userMessageFromException', () {
    test('retire le préfixe Exception:', () {
      expect(
        AppErrorHelper.userMessageFromException(Exception('Réseau indisponible')),
        'Réseau indisponible',
      );
    });

    test('retire le préfixe Error:', () {
      expect(
        AppErrorHelper.userMessageFromException(Error(), 'Fallback'),
        isNot(contains('Error:')),
      );
    });

    test('retourne le fallback si message vide', () {
      expect(
        AppErrorHelper.userMessageFromException(Exception(''), 'Erreur par défaut'),
        'Erreur par défaut',
      );
    });

    test('tronque les messages trop longs à 120 caractères', () {
      final long = 'A' * 150;
      final result = AppErrorHelper.userMessageFromException(Exception(long));
      expect(result.length, lessThanOrEqualTo(120));
      expect(result.endsWith('...'), isTrue);
    });

    test('conserve un message court tel quel', () {
      const msg = 'Identifiants incorrects';
      expect(
        AppErrorHelper.userMessageFromException(Exception(msg)),
        msg,
      );
    });
  });
}
