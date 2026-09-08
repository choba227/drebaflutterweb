import 'package:dreba_taxi_vtc/core/utils/auth_error_helper.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('AuthErrorHelper.userFriendlyAuthError', () {
    test('retourne un message guidé pour ApiException 10 (Google Play SHA)',
        () {
      const raw =
          'com.google.android.gms.common.api.ApiException: 10: DEVELOPER_ERROR';
      final friendly = AuthErrorHelper.userFriendlyAuthError(raw);

      expect(friendly, contains('SHA-1/SHA-256'));
      expect(friendly, contains('App Signing'));
      expect(friendly, contains('android/app/google-services.json'));
    });

    test('conserve le message brut quand il ne correspond pas à un cas connu',
        () {
      const raw = 'Mot de passe incorrect';
      expect(AuthErrorHelper.userFriendlyAuthError(raw), raw);
    });

    test('explique le second facteur SMS sans jargon Firebase', () {
      const raw =
          'Proof of ownership of a second factor is required to complete sign-in.';
      final friendly = AuthErrorHelper.userFriendlyAuthError(
        raw,
        'multi-factor-auth-required',
      );
      expect(friendly, contains('vérification SMS'));
      expect(friendly.toLowerCase(), isNot(contains('proof of ownership')));
    });
  });
}
