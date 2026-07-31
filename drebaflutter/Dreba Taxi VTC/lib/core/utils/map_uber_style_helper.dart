import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

/// Pins Dreba haute précision : A/B teardrop (pointe = lat/lng), client (disque bleu).
class MapUberStyleHelper {
  MapUberStyleHelper._();

  static const String pickupLabel = 'A';
  static const String destinationLabel = 'B';
  static const Color pickupPinColor = Color(0xFF34C759);
  static const Color destinationPinColor = Color(0xFFFF3B30);
  static const Color clientDotColor = Color(0xFF1E88E5);
  static double get stopHue => BitmapDescriptor.hueAzure;
  static String stopLabel(int index) => '${index + 1}';

  static BitmapDescriptor? _pickupIconCached;
  static BitmapDescriptor? _destinationIconCached;
  static BitmapDescriptor? _clientDotIconCached;

  static Future<void> preload() async {
    await Future.wait([
      _buildPickupIcon(),
      _buildDestinationIcon(),
      _buildClientDotIcon(),
    ]);
  }

  static BitmapDescriptor get locationIcon =>
      BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueOrange);
  static BitmapDescriptor get pickupIcon =>
      _pickupIconCached ?? locationIcon;
  static BitmapDescriptor get destinationIcon =>
      _destinationIconCached ?? locationIcon;
  static BitmapDescriptor get clientDotIcon =>
      _clientDotIconCached ??
      BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueAzure);
  static BitmapDescriptor get stopIcon =>
      BitmapDescriptor.defaultMarkerWithHue(stopHue);

  static Future<BitmapDescriptor> _buildPickupIcon() async {
    if (_pickupIconCached != null) return _pickupIconCached!;
    final icon = await _drawTeardropPin(
      label: 'A',
      bgColor: pickupPinColor,
    );
    _pickupIconCached = icon;
    return icon;
  }

  static Future<BitmapDescriptor> _buildDestinationIcon() async {
    if (_destinationIconCached != null) return _destinationIconCached!;
    final icon = await _drawTeardropPin(
      label: 'B',
      bgColor: destinationPinColor,
    );
    _destinationIconCached = icon;
    return icon;
  }

  static Future<BitmapDescriptor> _buildClientDotIcon() async {
    if (_clientDotIconCached != null) return _clientDotIconCached!;
    const size = 52.0;
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    const center = ui.Offset(size / 2, size / 2);
    const outer = 14.0;
    const inner = 9.0;

    final glowPaint = ui.Paint()
      ..color = clientDotColor.withValues(alpha: 0.22)
      ..maskFilter = const ui.MaskFilter.blur(ui.BlurStyle.normal, 4);
    canvas.drawCircle(center, outer + 2, glowPaint);

    final ringPaint = ui.Paint()
      ..color = Colors.white
      ..style = ui.PaintingStyle.fill;
    canvas.drawCircle(center, outer, ringPaint);

    final fillPaint = ui.Paint()..color = clientDotColor;
    canvas.drawCircle(center, inner, fillPaint);

    final picture = recorder.endRecording();
    final image = await picture.toImage(size.toInt(), size.toInt());
    final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
    final bytes = byteData?.buffer.asUint8List();
    _clientDotIconCached = bytes != null && bytes.isNotEmpty
        ? BitmapDescriptor.bytes(bytes)
        : BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueAzure);
    return _clientDotIconCached!;
  }

  /// Pin goutte : la pointe basse = coordonnée exacte (anchor 0.5, 1.0).
  static Future<BitmapDescriptor> _drawTeardropPin({
    required String label,
    required Color bgColor,
  }) async {
    const width = 56.0;
    const height = 72.0;
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);

    final tip = ui.Offset(width / 2, height - 4);
    final headCenter = ui.Offset(width / 2, 26);
    const headRadius = 18.0;

    // Ombre sol sous la pointe.
    final shadowPaint = ui.Paint()
      ..color = Colors.black.withValues(alpha: 0.18)
      ..maskFilter = const ui.MaskFilter.blur(ui.BlurStyle.normal, 3);
    canvas.drawOval(
      ui.Rect.fromCenter(
        center: tip.translate(0, 1),
        width: 14,
        height: 5,
      ),
      shadowPaint,
    );

    final path = ui.Path();
    // Cercle tête + pointe vers le bas.
    path.addOval(ui.Rect.fromCircle(center: headCenter, radius: headRadius));
    final left = ui.Offset(
      headCenter.dx - headRadius * math.cos(math.pi / 6),
      headCenter.dy + headRadius * math.sin(math.pi / 6),
    );
    final right = ui.Offset(
      headCenter.dx + headRadius * math.cos(math.pi / 6),
      headCenter.dy + headRadius * math.sin(math.pi / 6),
    );
    path.moveTo(left.dx, left.dy);
    path.lineTo(tip.dx, tip.dy);
    path.lineTo(right.dx, right.dy);
    path.close();

    final fillPaint = ui.Paint()..color = bgColor;
    canvas.drawPath(path, fillPaint);

    final borderPaint = ui.Paint()
      ..color = Colors.white
      ..style = ui.PaintingStyle.stroke
      ..strokeWidth = 2.5
      ..strokeJoin = ui.StrokeJoin.round;
    canvas.drawPath(path, borderPaint);

    final textPainter = TextPainter(
      textDirection: TextDirection.ltr,
      text: TextSpan(
        text: label,
        style: const TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w700,
          color: Colors.white,
          fontFamily: 'Poppins',
        ),
      ),
    )..layout();
    textPainter.paint(
      canvas,
      ui.Offset(
        headCenter.dx - textPainter.width / 2,
        headCenter.dy - textPainter.height / 2,
      ),
    );

    final picture = recorder.endRecording();
    final image = await picture.toImage(width.toInt(), height.toInt());
    final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
    final bytes = byteData?.buffer.asUint8List();
    if (bytes == null || bytes.isEmpty) {
      return BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueOrange);
    }
    return BitmapDescriptor.bytes(bytes);
  }

  /// Badge A/B identique aux marqueurs carte (overlay / listes).
  static Widget pinBadge({
    required String label,
    required Color backgroundColor,
    double size = 48,
  }) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: backgroundColor,
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 2.5),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.14),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      alignment: Alignment.center,
      child: Text(
        label,
        style: TextStyle(
          fontSize: size * 0.32,
          fontWeight: FontWeight.w700,
          color: Colors.white,
          fontFamily: 'Poppins',
        ),
      ),
    );
  }

  /// Pin destination centré (sélection sur carte).
  static Widget centeredDestinationPin({double size = 48}) => pinBadge(
        label: destinationLabel,
        backgroundColor: destinationPinColor,
        size: size,
      );

  /// Pin central étape 1 (pointe or au centre optique de la carte).
  static Widget centerMapPin({
    required Color headColor,
    required Color stemColor,
    required Color tipColor,
  }) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: headColor,
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white, width: 3),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.22),
                blurRadius: 10,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Center(
            child: Container(
              width: 9,
              height: 9,
              decoration: BoxDecoration(
                color: tipColor,
                shape: BoxShape.circle,
              ),
            ),
          ),
        ),
        Container(
          width: 3,
          height: 20,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [stemColor, tipColor],
            ),
            borderRadius: BorderRadius.circular(1.5),
          ),
        ),
        // Pointe + ombre sol — alignée au centre de la map.
        Stack(
          alignment: Alignment.center,
          clipBehavior: Clip.none,
          children: [
            Positioned(
              bottom: -1,
              child: Container(
                width: 14,
                height: 5,
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.20),
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
            ),
            Container(
              width: 11,
              height: 11,
              decoration: BoxDecoration(
                color: tipColor,
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 2),
                boxShadow: [
                  BoxShadow(
                    color: tipColor.withValues(alpha: 0.35),
                    blurRadius: 6,
                    spreadRadius: 0.5,
                  ),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }

  /// Marqueur A vert pour le départ — ancre pointe.
  static Marker pickupMarker({
    required MarkerId id,
    required LatLng position,
    int zIndex = 3,
  }) {
    return Marker(
      markerId: id,
      position: position,
      icon: pickupIcon,
      infoWindow: const InfoWindow(title: 'A', snippet: 'Départ'),
      zIndexInt: zIndex,
      flat: false,
      anchor: const ui.Offset(0.5, 1.0),
    );
  }

  /// Point bleu position actuelle / départ (pas le pin A).
  static Marker clientLocationMarker({
    required MarkerId id,
    required LatLng position,
    int zIndex = 10,
  }) {
    return Marker(
      markerId: id,
      position: position,
      icon: clientDotIcon,
      flat: true,
      anchor: const ui.Offset(0.5, 0.5),
      zIndexInt: zIndex,
      infoWindow: const InfoWindow(title: 'Ma position'),
    );
  }

  /// Marqueur B rouge pour l'arrivée — ancre pointe.
  static Marker destinationMarker({
    required MarkerId id,
    required LatLng position,
    int zIndex = 3,
  }) {
    return Marker(
      markerId: id,
      position: position,
      icon: destinationIcon,
      infoWindow: const InfoWindow(title: 'B', snippet: 'Arrivée'),
      zIndexInt: zIndex,
      flat: false,
      anchor: const ui.Offset(0.5, 1.0),
    );
  }

  /// Marqueur arrêt (1, 2, 3…).
  static Marker stopMarker({
    required MarkerId id,
    required LatLng position,
    required int stopIndex,
    int zIndex = 2,
  }) {
    return Marker(
      markerId: id,
      position: position,
      icon: stopIcon,
      infoWindow: InfoWindow(
        title: stopLabel(stopIndex),
        snippet: 'Arrêt ${stopIndex + 1}',
      ),
      zIndexInt: zIndex,
      flat: true,
      anchor: const ui.Offset(0.5, 1.0),
    );
  }
}
