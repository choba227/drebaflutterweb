import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

/// Helper pour obtenir l'icône appropriée selon le type de service du chauffeur.
///
/// **Spec icônes carte (client) :**
/// - Marqueur taxi style Uber généré en mémoire (plus d'icônes PNG chauffeur sur la carte)
/// - Taille cohérente et ancre centrée pour rotation/animation fluides
class DriverIconHelper {
  /// Taille d'affichage des marqueurs voiture sur la carte (cohérente avec pins A/B).
  static const double mapMarkerSize = 48.0;
  static const double mapMarkerImageSize = 48.0;

  static final Map<String, BitmapDescriptor> _mapIconCache = {};

  static String _normalizeType(String? serviceType) {
    final type = (serviceType ?? '').toUpperCase().trim();
    if (type == 'VIP' || type == 'STANDARD' || type == 'SIMPLE') return type;
    return 'SIMPLE';
  }

  /// Retourne le chemin de l'icône selon le type de service (carte, marqueurs)
  /// SIMPLE : SIMPLE.png | STANDARD : STANDARD.png | VIP : VIP.png
  static String getDriverIconPath(String? serviceType) {
    switch (_normalizeType(serviceType)) {
      case 'VIP':
        return 'assets/icons/VIP.png';
      case 'STANDARD':
        return 'assets/icons/STANDARD.png';
      case 'SIMPLE':
      default:
        return 'assets/icons/SIMPLE.png';
    }
  }

  /// Retourne le chemin de l'icône pour les cartes chauffeurs (liste, hors carte).
  /// SIMPLE : SIMPLE.png | STANDARD : STANDARD.png | VIP : VIP.png
  static String getDriverCardIconPath(String? serviceType) {
    switch (_normalizeType(serviceType)) {
      case 'VIP':
        return 'assets/icons/VIP.png';
      case 'STANDARD':
        return 'assets/icons/STANDARD.png';
      case 'SIMPLE':
      default:
        return 'assets/icons/SIMPLE.png';
    }
  }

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

  static Color _colorForType(String type) {
    switch (type) {
      case 'VIP':
        return const Color(0xFF111111);
      case 'STANDARD':
        return const Color(0xFFF59E0B);
      case 'SIMPLE':
      default:
        return const Color(0xFF2F2F2F);
    }
  }

  static Future<BitmapDescriptor> _buildUberTaxiMarker(Color color) async {
    const size = 48.0;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    const center = Offset(size / 2, size / 2);
    const radius = 15.0;

    final shadowPaint = Paint()
      ..color = Colors.black.withOpacity(0.12)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2);
    canvas.drawCircle(center.translate(0, 1), radius, shadowPaint);

    final fillPaint = Paint()..color = color;
    final borderPaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;

    canvas.drawCircle(center, radius - 0.5, fillPaint);
    canvas.drawCircle(center, radius - 0.5, borderPaint);

    final iconPainter = TextPainter(
      textDirection: TextDirection.ltr,
      text: TextSpan(
        text: String.fromCharCode(Icons.local_taxi_rounded.codePoint),
        style: TextStyle(
          fontSize: 20,
          fontFamily: Icons.local_taxi_rounded.fontFamily,
          package: Icons.local_taxi_rounded.fontPackage,
          color: Colors.white,
          fontWeight: FontWeight.w600,
        ),
      ),
    )..layout();
    iconPainter.paint(
      canvas,
      Offset(center.dx - iconPainter.width / 2, center.dy - iconPainter.height / 2),
    );

    final picture = recorder.endRecording();
    final image = await picture.toImage(size.toInt(), size.toInt());
    final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
    final bytes = byteData?.buffer.asUint8List();
    if (bytes == null || bytes.isEmpty) {
      return BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueOrange);
    }
    return BitmapDescriptor.bytes(bytes);
  }

  /// Retourne l'icône Google Maps (avec cache).
  static Future<BitmapDescriptor> getDriverMapIcon(String? serviceType) async {
    final type = _normalizeType(serviceType);
    final cached = _mapIconCache[type];
    if (cached != null) return cached;

    final icon = await _buildUberTaxiMarker(_colorForType(type));
    _mapIconCache[type] = icon;
    return icon;
  }
}
