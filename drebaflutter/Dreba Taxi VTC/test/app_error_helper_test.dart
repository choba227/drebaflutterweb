import 'package:flutter_test/flutter_test.dart';
import 'package:dreba_taxi_vtc/core/utils/app_error_helper.dart';

void main() {
  group('AppErrorHelper.userMessageFromException', () {
    test('enlève le préfixe Exception:', () {
      expect(
        AppErrorHelper.userMessageFromException(
          Exception('Code PIN incorrect.'),
          'Fallback',
        ),
        'Code PIN incorrect.',
      );
    });

    test('enlève le préfixe Error:', () {
      expect(
        AppErrorHelper.userMessageFromException(
          Error(),
          'Fallback',
        ),
        isNot(contains('Error:')),
      );
    });

    test('retourne fallback si message vide après nettoyage', () {
      expect(
        AppErrorHelper.userMessageFromException(Exception(), 'Erreur inconnue'),
        'Erreur inconnue',
      );
    });

    test('tronque à 120 caractères avec ...', () {
      final long = 'x' * 150;
      final result = AppErrorHelper.userMessageFromException(Exception(long), 'Fallback');
      expect(result.length, lessThanOrEqualTo(120));
      expect(result.endsWith('...'), isTrue);
    });
  });
}
