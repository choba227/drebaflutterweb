import 'package:dreba_taxi_vtc/core/utils/booking_route_guard.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('BookingRouteGuard.redirectForRidePath', () {
    test('ne redirige pas les routes auth / onboarding', () async {
      const authPaths = [
        '/welcome',
        '/welcome-choice',
        '/onboarding',
        '/client-login',
        '/driver-login',
        '/client-register',
        '/client-register-otp',
        '/client-register-finalize',
        '/driver-register',
        '/login',
        '/reservation',
        '/driver-selection',
      ];

      for (final path in authPaths) {
        final redirect = await BookingRouteGuard.redirectForRidePath(
          path: path,
          pathParameters: const {},
        );
        expect(
          redirect,
          isNull,
          reason: '$path ne doit pas être intercepté par le guard course',
        );
      }
    });

    test('autorise le brouillon publication driver-selection sans bookingId', () async {
      final redirect = await BookingRouteGuard.redirectForRidePath(
        path: '/driver-selection',
        pathParameters: const {},
      );
      expect(redirect, isNull);
    });

    test('autorise le suivi public track-ride', () async {
      final redirect = await BookingRouteGuard.redirectForRidePath(
        path: '/track-ride/abc123',
        pathParameters: const {'bookingId': 'abc123'},
      );
      expect(redirect, isNull);
    });
  });
}
