import 'package:flutter_test/flutter_test.dart';
import 'package:dreba_taxi_vtc/core/services/dreba_navigation_service.dart';

void main() {
  group('DrebaNavigationService', () {
    test('isPlatformSupported returns a boolean', () {
      expect(DrebaNavigationService.isPlatformSupported, isA<bool>());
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
