import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../constants/vehicle_assets.dart';

/// Helper pour obtenir l'icône appropriée selon le type de service du chauffeur.
///
/// **Spec icônes carte :**
/// - Marqueurs SVG Figma (`map_simple.svg`, `map_standard.svg`) rasterisés en PNG
/// - Orientation nord = haut du bitmap ; rotation carte via [Marker.rotation]
class DriverIconHelper {
  /// Hauteur d'affichage des marqueurs voiture sur la carte.
  static const double mapMarkerPrimarySize = 48.0;

  static final Map<String, BitmapDescriptor> _mapIconCache = {};

  static String _normalizeType(String? serviceType) =>
      VehicleAssets.normalizeType(serviceType);

  /// Illustration véhicule (liste, réservation, fiches).
  static String getDriverIconPath(String? serviceType) =>
      VehicleAssets.illustrationPath(serviceType);

  /// Alias — même asset que [getDriverIconPath].
  static String getDriverCardIconPath(String? serviceType) =>
      VehicleAssets.illustrationPath(serviceType);

  /// Précharge les icônes Google Maps pour éviter des lags en live.
  static Future<void> preloadMapIcons() async {
    await Future.wait([
      getDriverMapIcon('SIMPLE'),
      getDriverMapIcon('STANDARD'),
      getDriverMapIcon('VIP'),
    ]);
  }

  /// Retourne l'icône Google Maps depuis le cache (ou null si non prête).
  static BitmapDescriptor? getCachedMapIcon(String? serviceType) {
    return _mapIconCache[_normalizeType(serviceType)];
  }

  static double _devicePixelRatio() {
    final views = ui.PlatformDispatcher.instance.views;
    if (views.isEmpty) return 2.0;
    return views.first.devicePixelRatio;
  }

  static Size _renderSizeForType(String type) {
    const h = mapMarkerPrimarySize;
    switch (type) {
      case 'STANDARD':
        return Size(h * (141 / 259), h);
      case 'VIP':
      case 'SIMPLE':
      default:
        return Size(h * (101 / 256), h);
    }
  }

  static Future<BitmapDescriptor> _buildMapMarkerFromSvg(String type) async {
    final assetPath = VehicleAssets.mapMarkerPath(type);
    final size = _renderSizeForType(type);
    final dpr = _devicePixelRatio();
    final outW = (size.width * dpr).ceil();
    final outH = (size.height * dpr).ceil();

    try {
      final pictureInfo = await vg.loadPicture(SvgAssetLoader(assetPath), null);
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      canvas.scale(dpr);

      if (type == 'STANDARD') {
        // Export Figma horizontal : capot vers la droite → pivoter vers le nord.
        canvas.translate(size.width / 2, size.height / 2);
        canvas.rotate(-math.pi / 2);
        final scale = size.height / pictureInfo.size.width;
        canvas.scale(scale);
        canvas.translate(
          -pictureInfo.size.width / 2,
          -pictureInfo.size.height / 2,
        );
        canvas.drawPicture(pictureInfo.picture);
      } else {
        final scaleX = size.width / pictureInfo.size.width;
        final scaleY = size.height / pictureInfo.size.height;
        canvas.scale(scaleX, scaleY);
        canvas.drawPicture(pictureInfo.picture);
      }

      final picture = recorder.endRecording();
      final image = await picture.toImage(outW, outH);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      final bytes = byteData?.buffer.asUint8List();
      if (bytes != null && bytes.isNotEmpty) {
        return BitmapDescriptor.bytes(bytes);
      }
    } catch (_) {
      // Fallback ci-dessous.
    }

    return BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueOrange);
  }

  /// Retourne l'icône Google Maps (avec cache).
  static Future<BitmapDescriptor> getDriverMapIcon(String? serviceType) async {
    final type = _normalizeType(serviceType);
    final cached = _mapIconCache[type];
    if (cached != null) return cached;

    final icon = await _buildMapMarkerFromSvg(type);
    _mapIconCache[type] = icon;
    return icon;
  }
}
