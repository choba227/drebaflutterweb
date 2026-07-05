import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dreba_taxi_vtc/core/utils/firestore_error_helper.dart';

void main() {
  group('FirestoreErrorHelper.userFriendlyMessage', () {
    test('unavailable → message réseau', () {
      final msg = FirestoreErrorHelper.userFriendlyMessage(
        FirebaseException(plugin: 'firestore', code: 'unavailable'),
      );
      expect(msg, contains('internet'));
    });

    test('converted Future → message réseau', () {
      final msg = FirestoreErrorHelper.userFriendlyMessage(
        Exception(
          'Dart exception thrown from converted Future. Use the properties error and stack',
        ),
      );
      expect(msg, contains('internet'));
    });

    test('permission-denied → reconnecter', () {
      final msg = FirestoreErrorHelper.userFriendlyMessage(
        FirebaseException(plugin: 'firestore', code: 'permission-denied'),
      );
      expect(msg.toLowerCase(), contains('reconnectez'));
    });

    test('minified TypeError → message générique', () {
      final msg = FirestoreErrorHelper.userFriendlyMessage(
        Exception("TypeError: Instance of 'minified:wR' is not a subtype"),
      );
      expect(msg, contains('enregistrer la réservation'));
    });
  });
}
