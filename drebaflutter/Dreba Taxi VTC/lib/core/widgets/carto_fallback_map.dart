import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' as g;
import 'package:latlong2/latlong.dart' as ll;

import '../theme/app_theme.dart';

class CartoFallbackMap extends StatelessWidget {
  final g.LatLng center;
  final g.LatLng? pickupLocation;
  final g.LatLng? destinationLocation;
  final g.LatLng? clientLocation;
  final List<g.LatLng>? routePoints;
  final List<g.Marker>? extraMarkers;
  final bool interactive;
  final bool showAttributionHint;

  const CartoFallbackMap({
    super.key,
    required this.center,
    this.pickupLocation,
    this.destinationLocation,
    this.clientLocation,
    this.routePoints,
    this.extraMarkers,
    this.interactive = true,
    this.showAttributionHint = true,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final tileUrl = isDark
        ? 'https://{s}.basemaps.cartocdn.com/dark_all/{z}/{x}/{y}{r}.png'
        : 'https://{s}.basemaps.cartocdn.com/light_all/{z}/{x}/{y}{r}.png';

    final centerLl = ll.LatLng(center.latitude, center.longitude);
    final polylinePoints = (routePoints ?? const <g.LatLng>[])
        .map((p) => ll.LatLng(p.latitude, p.longitude))
        .toList(growable: false);

    final markers = <g.Marker>[
      ...?extraMarkers,
      if (pickupLocation != null)
        g.Marker(
          markerId: const g.MarkerId('fallback_pickup'),
          position: pickupLocation!,
        ),
      if (destinationLocation != null)
        g.Marker(
          markerId: const g.MarkerId('fallback_destination'),
          position: destinationLocation!,
        ),
      if (clientLocation != null)
        g.Marker(
          markerId: const g.MarkerId('fallback_client'),
          position: clientLocation!,
        ),
    ];

    return Stack(
      fit: StackFit.expand,
      children: [
        FlutterMap(
          options: MapOptions(
            initialCenter: centerLl,
            initialZoom: 13.0,
            minZoom: 10.0,
            maxZoom: 19.0,
            interactionOptions: InteractionOptions(
              flags: interactive
                  ? InteractiveFlag.all
                  : InteractiveFlag.none,
            ),
          ),
          children: [
            TileLayer(
              urlTemplate: tileUrl,
              subdomains: const ['a', 'b', 'c', 'd'],
              userAgentPackageName: 'dreba_taxi_vtc',
              retinaMode: true,
            ),
            if (polylinePoints.length >= 2)
              PolylineLayer(
                polylines: [
                  Polyline(
                    points: polylinePoints,
                    strokeWidth: 4,
                    color: AppTheme.primaryOrange.withOpacity(0.85),
                  ),
                ],
              ),
            if (markers.isNotEmpty)
              MarkerLayer(
                markers: markers.map(_toFlutterMapMarker).toList(growable: false),
              ),
          ],
        ),
        IgnorePointer(
          child: Align(
            alignment: Alignment.center,
            child: _RadarPulse(
              color: isDark ? AppTheme.accentGold : AppTheme.primaryOrange,
            ),
          ),
        ),
        if (showAttributionHint)
          Positioned(
            left: 10,
            bottom: 10,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: theme.colorScheme.surface.withOpacity(0.88),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: theme.colorScheme.outlineVariant.withOpacity(0.6),
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                child: Text(
                  'Carte simplifiée (Carto) — Google indisponible',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  static Marker _toFlutterMapMarker(g.Marker m) {
    Color color;
    final id = m.markerId.value;
    if (id.contains('destination')) {
      color = AppTheme.primaryOrange;
    } else if (id.contains('client')) {
      color = const Color(0xFF2196F3);
    } else if (id.contains('real_match') || id.contains('driver')) {
      color = AppTheme.accentGold;
    } else {
      color = AppTheme.primaryGreen;
    }

    return Marker(
      point: ll.LatLng(m.position.latitude, m.position.longitude),
      width: 28,
      height: 28,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: color.withOpacity(0.95),
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white, width: 2),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.18),
              blurRadius: 8,
              offset: const Offset(0, 3),
            ),
          ],
        ),
      ),
    );
  }
}

class _RadarPulse extends StatefulWidget {
  final Color color;
  const _RadarPulse({required this.color});

  @override
  State<_RadarPulse> createState() => _RadarPulseState();
}

class _RadarPulseState extends State<_RadarPulse>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c;

  @override
  void initState() {
    super.initState();
    _c = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) {
        final t = _c.value; // 0..1
        return CustomPaint(
          size: const Size(220, 220),
          painter: _RadarPainter(color: widget.color, t: t),
        );
      },
    );
  }
}

class _RadarPainter extends CustomPainter {
  final Color color;
  final double t;

  _RadarPainter({required this.color, required this.t});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final base = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0;

    for (var i = 0; i < 3; i++) {
      final localT = (t + i * 0.33) % 1.0;
      final radius = 18 + localT * (size.shortestSide * 0.42);
      final opacity = (1 - localT) * 0.35;
      base.color = color.withOpacity(opacity);
      canvas.drawCircle(center, radius, base);
    }

    final dot = Paint()
      ..style = PaintingStyle.fill
      ..color = color.withOpacity(0.9);
    canvas.drawCircle(center, 6, dot);
  }

  @override
  bool shouldRepaint(covariant _RadarPainter oldDelegate) {
    return oldDelegate.t != t || oldDelegate.color != color;
  }
}

