// Tests de base pour Dréba Taxi VTC
import 'package:flutter_test/flutter_test.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import 'package:dreba_taxi_vtc/core/constants/app_animations.dart';
import 'package:dreba_taxi_vtc/core/constants/map_bounds.dart';

void main() {
  group('MapBounds', () {
    test('contains retourne true pour un point dans Niamey', () {
      expect(MapBounds.contains(13.5127, 2.1124), isTrue);
      expect(MapBounds.contains(13.40, 1.95), isTrue);
      expect(MapBounds.contains(13.65, 2.25), isTrue);
    });

    test('contains retourne false pour un point hors Niamey', () {
      expect(MapBounds.contains(14.0, 2.0), isFalse);
      expect(MapBounds.contains(13.0, 1.0), isFalse);
    });

    test('containsPosition fonctionne avec LatLng', () {
      expect(MapBounds.containsPosition(const LatLng(13.5127, 2.1124)), isTrue);
      expect(MapBounds.containsPosition(const LatLng(0, 0)), isFalse);
    });

    test('niamey bounds est valide', () {
      expect(MapBounds.niamey.southwest.latitude, 13.40);
      expect(MapBounds.niamey.northeast.latitude, 13.65);
    });
  });

  group('AppAnimations', () {
    test('durées définies et positives', () {
      expect(AppAnimations.interaction.inMilliseconds, 200);
      expect(AppAnimations.transition.inMilliseconds, 400);
      expect(AppAnimations.pulse.inMilliseconds, 1500);
      expect(AppAnimations.routeDraw.inMilliseconds, 1800);
    });

    test('courbes non nulles', () {
      expect(AppAnimations.defaultCurve, isNotNull);
      expect(AppAnimations.exitCurve, isNotNull);
    });
  });
}
