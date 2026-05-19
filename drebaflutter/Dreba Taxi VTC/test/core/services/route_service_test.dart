import 'package:flutter_test/flutter_test.dart';
import 'package:dreba_taxi_vtc/core/services/route_service.dart';

void main() {
  group('RouteService', () {
    group('calculateDistance (Haversine)', () {
      test('returns 0 for same point', () {
        const lat = 5.3698;
        const lng = 10.1382;
        final d = RouteService.calculateDistance(lat, lng, lat, lng);
        expect(d, 0);
      });

      test('returns positive distance for two distinct points', () {
        // Dakar ~ Paris : ordre de grandeur ~ 4000 km
        const lat1 = 14.7167;
        const lng1 = -17.4677;
        const lat2 = 48.8566;
        const lng2 = 2.3522;
        final d = RouteService.calculateDistance(lat1, lng1, lat2, lng2);
        expect(d, greaterThan(0));
        expect(d, closeTo(4.2e6, 5e5)); // ~4200 km en mètres (±500 km)
      });

      test('distance A->B equals B->A', () {
        const lat1 = 5.3698;
        const lng1 = 10.1382;
        const lat2 = 6.1372;
        const lng2 = 1.2123;
        final d1 = RouteService.calculateDistance(lat1, lng1, lat2, lng2);
        final d2 = RouteService.calculateDistance(lat2, lng2, lat1, lng1);
        expect(d1, d2);
      });
    });
  });
}
