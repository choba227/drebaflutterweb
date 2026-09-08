import 'package:dreba_taxi_vtc/core/models/client_model.dart';
import 'package:dreba_taxi_vtc/core/utils/profile_completion_helper.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('ProfileCompletionHelper phone placeholder', () {
    test('traite 00000000 et vide comme numéro à saisir', () {
      expect(ProfileCompletionHelper.isPlaceholderPhone('00000000'), isTrue);
      expect(ProfileCompletionHelper.isPlaceholderPhone('+22700000000'), isTrue);
      expect(ProfileCompletionHelper.isPlaceholderPhone(''), isTrue);
      expect(ProfileCompletionHelper.isPlaceholderPhone(null), isTrue);
      expect(ProfileCompletionHelper.editableLocalPhone('00000000'), isEmpty);
    });

    test('conserve un vrai numéro nigérien', () {
      expect(ProfileCompletionHelper.isPlaceholderPhone('87776776'), isFalse);
      expect(
        ProfileCompletionHelper.editableLocalPhone('+22787776776'),
        '87776776',
      );
    });

    test('un client Google sans numéro n\'est pas prêt', () {
      final client = Client(
        clientId: 'uid123',
        phone: '00000000',
        firstName: 'Amina',
        lastName: 'Issa',
        pinHash: '',
        firebaseUid: 'uid123',
      );
      expect(ProfileCompletionHelper.isClientProfileComplete(client), isFalse);
      expect(ProfileCompletionHelper.isClientAccountReady(client), isFalse);
    });
  });
}
