import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dreba_taxi_vtc/core/utils/firestore_payload_helper.dart';

void main() {
  group('FirestorePayloadHelper.normalizeLocationMap', () {
    test('convertit string/num en doubles', () {
      final map = FirestorePayloadHelper.normalizeLocationMap({
        'lat': '13.5123',
        'lng': 2.1098,
      });
      expect(map['lat'], 13.5123);
      expect(map['lng'], 2.1098);
      expect(map['latitude'], 13.5123);
      expect(map['longitude'], 2.1098);
    });
  });

  group('FirestorePayloadHelper.sanitizeForWrite', () {
    test('supprime NaN et valeurs non supportées', () {
      final out = FirestorePayloadHelper.sanitizeForWrite({
        'price': double.nan,
        'ok': 1500,
        'nested': {'bad': Object(), 'good': 'x'},
      });
      expect(out.containsKey('price'), isFalse);
      expect(out['ok'], 1500);
      expect(out['nested'], {'good': 'x'});
    });

    test('conserve FieldValue et Timestamp', () {
      final ts = Timestamp.fromMillisecondsSinceEpoch(1);
      final out = FirestorePayloadHelper.sanitizeForWrite({
        'createdAt': FieldValue.serverTimestamp(),
        'scheduledDateTime': ts,
      });
      expect(out['createdAt'], isA<FieldValue>());
      expect(out['scheduledDateTime'], ts);
    });
  });

  group('FirestorePayloadHelper.prepareBookingCreatePayload', () {
    test('payload réaliste de publication client', () {
      final payload = FirestorePayloadHelper.prepareBookingCreatePayload({
        'status': 'pending',
        'pickupAddress': 'Niamey',
        'pickupLocation': {
          'lat': 13.5,
          'lng': 2.1,
        },
        'destinationLocation': {
          'latitude': '13.6',
          'longitude': '2.2',
        },
        'estimatedPrice': 2500,
        'estimatedDuration': 12.0,
        'routeCoordinates': [
          [13.5, 2.1],
          [13.55, 2.15],
        ],
        'priceQuoteSnapshot': {
          'finalPrice': 2500,
          'promoActive': false,
        },
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });

      expect(payload['status'], 'pending');
      expect(payload['pickupLocation'], isA<Map>());
      expect(payload['destinationLocation'], isA<Map>());
      expect(payload['routeCoordinates'], isA<List>());
      expect(payload['estimatedDuration'], 12.0);
      expect(payload.containsKey('createdAt'), isTrue);
      expect(payload.containsKey('updatedAt'), isTrue);
      _assertJsonSafe(payload);
    });
  });
}

void _assertJsonSafe(dynamic value) {
  if (value == null) return;
  if (value is bool || value is String || value is num) return;
  if (value is FieldValue || value is Timestamp) return;
  if (value is Map) {
    for (final entry in value.entries) {
      expect(entry.key, isA<String>());
      _assertJsonSafe(entry.value);
    }
    return;
  }
  if (value is List) {
    for (final item in value) {
      _assertJsonSafe(item);
    }
    return;
  }
  fail('Type non supporté: ${value.runtimeType}');
}
