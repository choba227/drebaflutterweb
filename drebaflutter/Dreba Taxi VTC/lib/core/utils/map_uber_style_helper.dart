import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

/// Pins style Uber : A (vert départ), B (rouge arrivée), client (point bleu).
class MapUberStyleHelper {
  MapUberStyleHelper._();

  static const String pickupLabel = 'A';
  static const String destinationLabel = 'B';
  static const Color pickupPinColor = Color(0xFF34C759);
  static const Color destinationPinColor = Color(0xFFFF3B30);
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
      _clientDotIconCached ?? BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueAzure);
  static BitmapDescriptor get stopIcon =>
      BitmapDescriptor.defaultMarkerWithHue(stopHue);

  static Future<BitmapDescriptor> _buildPickupIcon() async {
    if (_pickupIconCached != null) return _pickupIconCached!;
    final icon = await _drawUberStylePin(
      label: 'A',
      bgColor: pickupPinColor,
      borderColor: Colors.white,
    );
    _pickupIconCached = icon;
    return icon;
  }

  static Future<BitmapDescriptor> _buildDestinationIcon() async {
    if (_destinationIconCached != null) return _destinationIconCached!;
    final icon = await _drawUberStylePin(
      label: 'B',
      bgColor: destinationPinColor,
      borderColor: Colors.white,
    );
    _destinationIconCached = icon;
    return icon;
  }

  static Future<BitmapDescriptor> _buildClientDotIcon() async {
    if (_clientDotIconCached != null) return _clientDotIconCached!;
    const size = 44.0;
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    const center = ui.Offset(size / 2, size / 2);
    const radius = 10.0;

    final shadowPaint = ui.Paint()
      ..color = Colors.black.withOpacity(0.1)
      ..maskFilter = const ui.MaskFilter.blur(ui.BlurStyle.normal, 2);
    canvas.drawCircle(center.translate(0, 1), radius, shadowPaint);

    final fillPaint = ui.Paint()..color = const Color(0xFF2196F3);
    final borderPaint = ui.Paint()
      ..color = Colors.white
      ..style = ui.PaintingStyle.stroke
      ..strokeWidth = 2;
    canvas.drawCircle(center, radius, fillPaint);
    canvas.drawCircle(center, radius, borderPaint);

    final picture = recorder.endRecording();
    final image = await picture.toImage(size.toInt(), size.toInt());
    final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
    final bytes = byteData?.buffer.asUint8List();
    _clientDotIconCached = bytes != null && bytes.isNotEmpty
        ? BitmapDescriptor.bytes(bytes)
        : BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueAzure);
    return _clientDotIconCached!;
  }

  static Future<BitmapDescriptor> _drawUberStylePin({
    required String label,
    required Color bgColor,
    required Color borderColor,
  }) async {
    const size = 48.0;
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    const center = ui.Offset(size / 2, size / 2);
    const radius = 15.0;

    final shadowPaint = ui.Paint()
      ..color = Colors.black.withOpacity(0.12)
      ..maskFilter = const ui.MaskFilter.blur(ui.BlurStyle.normal, 2);
    canvas.drawCircle(center.translate(0, 1), radius, shadowPaint);

    final fillPaint = ui.Paint()..color = bgColor;
    final borderPaint = ui.Paint()
      ..color = borderColor
      ..style = ui.PaintingStyle.stroke
      ..strokeWidth = 2;
    canvas.drawCircle(center, radius - 0.5, fillPaint);
    canvas.drawCircle(center, radius - 0.5, borderPaint);

    final textPainter = TextPainter(
      textDirection: TextDirection.ltr,
      text: TextSpan(
        text: label,
        style: const TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w700,
          color: Colors.white,
          fontFamily: 'Poppins',
        ),
      ),
    )..layout();
    textPainter.paint(
      canvas,
      ui.Offset(
        center.dx - textPainter.width / 2,
        center.dy - textPainter.height / 2,
      ),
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

  /// Badge A/B identique aux marqueurs carte (overlay centré étape 1, fallback Carto).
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
        border: Border.all(color: Colors.white, width: 2),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.12),
            blurRadius: 2,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      alignment: Alignment.center,
      child: Text(
        label,
        style: const TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w700,
          color: Colors.white,
          fontFamily: 'Poppins',
        ),
      ),
    );
  }

  /// Pin destination centré (sélection sur carte, style Uber).
  static Widget centeredDestinationPin({double size = 48}) => pinBadge(
        label: destinationLabel,
        backgroundColor: destinationPinColor,
        size: size,
      );

  /// Marqueur style Uber : A vert pour le départ.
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
      flat: true,
      anchor: const ui.Offset(0.5, 0.5),
    );
  }

  /// Marqueur position client : point bleu (pas le pin A).
  static Marker clientLocationMarker({
    required MarkerId id,
    required LatLng position,
    int zIndex = 4,
  }) {
    return Marker(
      markerId: id,
      position: position,
      icon: clientDotIcon,
      flat: true,
      anchor: const ui.Offset(0.5, 0.5),
      zIndexInt: zIndex,
    );
  }

  /// Point bleu position client / départ (pas le pin A).
  static Marker clientLocationMarker({
    required MarkerId id,
    required LatLng position,
    int zIndex = 4,
  }) {
    return Marker(
      markerId: id,
      position: position,
      icon: clientDotIcon,
      flat: true,
      anchor: const ui.Offset(0.5, 0.5),
      zIndexInt: zIndex,
    );
  }

  /// Marqueur style Uber : B rouge pour l'arrivée.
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
      flat: true,
      anchor: const ui.Offset(0.5, 0.5),
    );
  }

  /// Marqueur style Uber pour un arrêt (1, 2, 3…).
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
