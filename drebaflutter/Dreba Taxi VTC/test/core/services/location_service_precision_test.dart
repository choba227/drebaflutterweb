import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';

import 'package:dreba_taxi_vtc/core/services/location_service.dart';

void main() {
  group('LocationService précision', () {
    test('accuracyHaloRadius borne entre 16 et 90 m', () {
      expect(LocationService.accuracyHaloRadius(null), 38.0);
      expect(LocationService.accuracyHaloRadius(5), 16.0);
      expect(LocationService.accuracyHaloRadius(40), 40.0);
      expect(LocationService.accuracyHaloRadius(200), 90.0);
    });

    test('precisionSettings booking retourne settings non nuls', () {
      final settings = LocationService.precisionSettings(
        mode: LocationPrecisionMode.booking,
      );
      expect(settings.accuracy, isNot(LocationAccuracy.lowest));
      expect(settings.timeLimit, isNotNull);
    });

    test('precisionSettings stream (indefinite) sans timeLimit', () {
      final settings = LocationService.precisionSettings(
        mode: LocationPrecisionMode.tracking,
        indefinite: true,
      );
      expect(settings.timeLimit, isNull);
      expect(settings.distanceFilter, 0);
    });

    test('getPositionStream booking utilise un filtre à 0 m', () {
      final settings = LocationService.precisionSettings(
        mode: LocationPrecisionMode.booking,
        distanceFilter: 0,
        indefinite: true,
      );
      expect(settings.timeLimit, isNull);
      expect(settings.distanceFilter, 0);
      expect(settings.accuracy, isNot(LocationAccuracy.lowest));
    });

    test('seuils accuracy documentés (bande 5–20 m)', () {
      expect(LocationService.goodAccuracyMeters, 8.0);
      expect(LocationService.acceptableAccuracyMeters, 20.0);
      expect(LocationService.retryAccuracyMeters, 20.0);
    });
  });
}
