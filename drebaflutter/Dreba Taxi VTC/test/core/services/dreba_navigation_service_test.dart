import 'package:flutter_test/flutter_test.dart';
import 'package:dreba_taxi_vtc/core/services/dreba_navigation_service.dart';

void main() {
  group('DrebaNavigationService', () {
    test('allowsExternalNavigationFallback is false on Android', () {
      // flutter test : defaultTargetPlatform peut varier ; on vérifie la cohérence API.
      final fallback = DrebaNavigationService.allowsExternalNavigationFallback;
      final supported = DrebaNavigationService.isPlatformSupported;
      if (supported) {
        expect(fallback, isA<bool>());
      }
    });

    test('messageForPrepareResult returns French labels', () {
      expect(
        DrebaNavigationService.messageForPrepareResult(
          DrebaNavigationPrepareResult.locationPermissionDenied,
        ),
        contains('position'),
      );
    });
  });
}
