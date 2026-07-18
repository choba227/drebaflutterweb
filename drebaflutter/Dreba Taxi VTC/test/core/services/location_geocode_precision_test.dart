import 'package:dreba_taxi_vtc/core/services/location_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('LocationService geocode precision', () {
    test('pickBestGeocodeResult préfère ROOFTOP aux Plus Codes', () {
      final best = LocationService.pickBestGeocodeResult([
        {
          'formatted_address': '7QXX+2Q Niamey',
          'types': ['plus_code'],
          'geometry': {
            'location_type': 'APPROXIMATE',
            'location': {'lat': 13.51, 'lng': 2.11},
          },
          'address_components': [],
        },
        {
          'formatted_address': 'Avenue de l\'Afrique, Niamey',
          'types': ['route'],
          'geometry': {
            'location_type': 'ROOFTOP',
            'location': {'lat': 13.512, 'lng': 2.109},
          },
          'address_components': [
            {
              'long_name': 'Avenue de l\'Afrique',
              'types': ['route'],
            },
            {
              'long_name': 'Niamey',
              'types': ['locality'],
            },
          ],
        },
      ]);

      expect(best, isNotNull);
      expect(best!['geometry']['location_type'], 'ROOFTOP');
    });

    test('seuils précision bande 5–20 m', () {
      expect(LocationService.goodAccuracyMeters, 8.0);
      expect(LocationService.acceptableAccuracyMeters, 20.0);
      expect(LocationService.retryAccuracyMeters, 20.0);
    });
  });
}
