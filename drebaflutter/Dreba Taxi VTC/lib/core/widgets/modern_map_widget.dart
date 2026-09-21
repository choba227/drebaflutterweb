import 'dart:async';

import 'package:flutter/foundation.dart' show Factory, kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../config/google_maps_config.dart';
import '../constants/map_bounds.dart';
import '../theme/app_theme.dart';
import '../utils/map_uber_style_helper.dart';

class ModernMapWidget extends StatefulWidget {
  final double? initialLat;
  final double? initialLng;
  final LatLng? pickupLocation;
  final LatLng? destinationLocation;

  /// Arrêts intermédiaires (ordre 1, 2, 3…) — pins style Uber.
  final List<LatLng>? stops;

  /// Position actuelle du client (affichée avec un pulse clignotant bleu).
  final LatLng? clientLocation;
  final Function(LatLng point)? onMapTap;
  final Function(LatLng point)? onMapLongPress;
  final bool show3DEffect;
  final bool showMyLocationButton;

  /// Afficher les contrôles de zoom natifs (+/-) en plus des gestes.
  final bool showZoomControls;

  /// Désactive le pan (aperçu lecture seule).
  final bool scrollGesturesEnabled;

  /// Désactive le zoom gestuel (aperçu lecture seule).
  final bool zoomGesturesEnabled;

  /// Active les animations décoratives (cercles “pulse”).
  /// Désactivé par défaut pour éviter les rebuilds fréquents sur `GoogleMap`.
  final bool animatePulse;

  /// Zone de recherche visible (rayon en mètres autour du pickup).
  final double? searchRadiusMeters;
  final List<Polyline>? polylines;

  /// Points de la route pour afficher une médiane animée (pickup → arrêts → destination).
  final List<LatLng>? routePointsForAnimation;
  final List<Marker>? customMarkers;

  /// Masque le pin A départ (ex. accueil : position via myLocation bleu).
  final bool showPickupMarker;

  /// Masque le pin B arrivée (ex. confirmation : pin de sélection destination).
  final bool showDestinationMarker;

  /// Suivi caméra style navigation (chauffeur) — pause auto si l'utilisateur pan.
  final LatLng? followTarget;
  final double? followBearing;
  final bool followCamera;

  const ModernMapWidget({
    super.key,
    this.initialLat,
    this.initialLng,
    this.pickupLocation,
    this.destinationLocation,
    this.stops,
    this.clientLocation,
    this.onMapTap,
    this.onMapLongPress,
    this.show3DEffect = true,
    this.showMyLocationButton = true,
    this.showZoomControls = true,
    this.scrollGesturesEnabled = true,
    this.zoomGesturesEnabled = true,
    this.animatePulse = false,
    this.searchRadiusMeters,
    this.polylines,
    this.routePointsForAnimation,
    this.customMarkers,
    this.showPickupMarker = true,
    this.showDestinationMarker = true,
    this.followTarget,
    this.followBearing,
    this.followCamera = false,
  });

  @override
  State<ModernMapWidget> createState() => _ModernMapWidgetState();
}

class _ModernMapWidgetState extends State<ModernMapWidget> {
  final Completer<GoogleMapController> _mapController = Completer();
  GoogleMapController? _controller;
  Timer? _pulseTimer;
  double _pulseProgress = 0.0; // 0..1
  double _currentZoom = 13.0;
  LatLng? _cameraTarget;
  bool _mapReady = false;
  bool _mapLoadTimedOut = false;
  Timer? _webMapTimeout;
  bool _userPausedFollow = false;
  Timer? _resumeFollowTimer;
  DateTime? _lastFollowAt;
  bool _programmaticCamera = false;
  int _followGeneration = 0;

  @override
  void initState() {
    super.initState();
    MapUberStyleHelper.preload().then((_) {
      if (mounted) setState(() {});
    });
    if (widget.animatePulse) {
      // Throttle: éviter les rebuilds trop fréquents d’un PlatformView.
      _pulseTimer = Timer.periodic(const Duration(milliseconds: 450), (_) {
        if (!mounted) return;
        setState(() {
          _pulseProgress += 0.18;
          if (_pulseProgress >= 1.0) _pulseProgress -= 1.0;
        });
      });
    }

    if (kIsWeb) {
      _webMapTimeout = Timer(const Duration(seconds: 12), () {
        if (!mounted || _mapReady) return;
        setState(() => _mapLoadTimedOut = true);
      });
    }
  }

  @override
  void didUpdateWidget(covariant ModernMapWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.followCamera &&
        widget.followTarget != null &&
        !_userPausedFollow) {
      final moved =
          oldWidget.followTarget == null ||
          oldWidget.followTarget!.latitude != widget.followTarget!.latitude ||
          oldWidget.followTarget!.longitude != widget.followTarget!.longitude ||
          oldWidget.followBearing != widget.followBearing;
      if (moved) {
        _followCameraSoft();
      }
    }
  }

  Future<void> _followCameraSoft() async {
    if (!widget.followCamera || widget.followTarget == null) return;
    if (_userPausedFollow || !_mapReady || _programmaticCamera) return;
    final now = DateTime.now();
    // Évite les animations qui se chevauchent (fight caméra).
    if (_lastFollowAt != null &&
        now.difference(_lastFollowAt!) < const Duration(milliseconds: 1200)) {
      return;
    }
    _lastFollowAt = now;
    final controller = _controller;
    if (controller == null) return;
    final generation = ++_followGeneration;
    _programmaticCamera = true;
    try {
      // moveCamera : suivi fluide sans empiler des animateCamera.
      await controller.moveCamera(
        CameraUpdate.newCameraPosition(
          CameraPosition(
            target: widget.followTarget!,
            zoom: _currentZoom < 14 ? 16 : _currentZoom.clamp(15.0, 18.0),
            tilt: widget.show3DEffect ? 48 : 0,
            bearing: widget.followBearing ?? 0,
          ),
        ),
      );
    } catch (_) {
    } finally {
      if (generation == _followGeneration) {
        _programmaticCamera = false;
      }
    }
  }

  void _onUserCameraGesture() {
    if (!widget.followCamera || _programmaticCamera) return;
    _userPausedFollow = true;
    _resumeFollowTimer?.cancel();
    _resumeFollowTimer = Timer(const Duration(seconds: 8), () {
      if (!mounted) return;
      _userPausedFollow = false;
      _followCameraSoft();
    });
  }

  Future<void> _centerMap() async {
    final pickup = widget.pickupLocation;
    final destination = widget.destinationLocation;

    // Si on a A et B, on centre la carte pour contenir les deux.
    if (pickup != null && destination != null) {
      final southLat = pickup.latitude < destination.latitude
          ? pickup.latitude
          : destination.latitude;
      final northLat = pickup.latitude > destination.latitude
          ? pickup.latitude
          : destination.latitude;
      final westLng = pickup.longitude < destination.longitude
          ? pickup.longitude
          : destination.longitude;
      final eastLng = pickup.longitude > destination.longitude
          ? pickup.longitude
          : destination.longitude;
      final bounds = LatLngBounds(
        southwest: LatLng(southLat, westLng),
        northeast: LatLng(northLat, eastLng),
      );
      final controller = await _getController();
      if (controller != null) {
        try {
          await controller.animateCamera(
            CameraUpdate.newLatLngBounds(bounds, 68),
          );
          return;
        } catch (_) {
          // Fallback sur un centre simple si newLatLngBounds échoue.
          await controller.animateCamera(
            CameraUpdate.newCameraPosition(
              CameraPosition(target: pickup, zoom: 14),
            ),
          );
          return;
        }
      }
    }

    // Sinon, on centre comme avant.
    if (pickup != null) {
      await _animateCamera(pickup, 15.0);
      return;
    }
    if (widget.initialLat != null && widget.initialLng != null) {
      await _animateCamera(
        LatLng(widget.initialLat!, widget.initialLng!),
        13.0,
      );
      return;
    }
    await _animateCamera(const LatLng(13.5127, 2.1124), 13.0);
  }

  Future<void> _onMapTap(LatLng point) async {
    // Carte lecture seule (salle d'attente, aperçu) : pas de snackbar Niamey.
    if (widget.onMapTap == null) return;

    if (!MapBounds.containsPosition(point)) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Veuillez sélectionner une position dans Niamey'),
            backgroundColor: AppTheme.accentGold,
            duration: Duration(seconds: 2),
          ),
        );
      }
      return;
    }

    widget.onMapTap!(point);
  }

  Future<void> _onMapLongPress(LatLng point) async {
    if (widget.onMapLongPress != null) {
      widget.onMapLongPress!(point);
    }
  }

  Set<Marker> _buildMarkers() {
    final markers = <Marker>{};

    if (widget.customMarkers != null) {
      markers.addAll(widget.customMarkers!);
    }

    // Pins style Uber : A (départ), B (arrivée), 1 2 3 (arrêts)
    if (widget.showPickupMarker && widget.pickupLocation != null) {
      markers.add(
        MapUberStyleHelper.pickupMarker(
          id: const MarkerId('pickup'),
          position: widget.pickupLocation!,
        ),
      );
    }
    if (widget.showDestinationMarker && widget.destinationLocation != null) {
      markers.add(
        MapUberStyleHelper.destinationMarker(
          id: const MarkerId('destination'),
          position: widget.destinationLocation!,
        ),
      );
    }
    final stops = widget.stops ?? [];
    for (var i = 0; i < stops.length; i++) {
      markers.add(
        MapUberStyleHelper.stopMarker(
          id: MarkerId('stop_$i'),
          position: stops[i],
          stopIndex: i,
        ),
      );
    }

    return markers;
  }

  Set<Polyline> _getDisplayPolylines() {
    if (widget.polylines != null && widget.polylines!.isNotEmpty) {
      return Set<Polyline>.of(widget.polylines!);
    }
    final routePoints = widget.routePointsForAnimation;
    if (routePoints == null || routePoints.length < 2) {
      return const <Polyline>{};
    }
    return {
      Polyline(
        polylineId: const PolylineId('route'),
        points: routePoints,
        width: 4,
        color: AppTheme.primaryOrange,
        geodesic: true,
      ),
    };
  }

  @override
  Widget build(BuildContext context) {
    final markers = _buildMarkers();
    final polylines = _getDisplayPolylines();
    final circles = _buildPulseCircles();
    final center =
        widget.pickupLocation ??
        (widget.initialLat != null && widget.initialLng != null
            ? LatLng(widget.initialLat!, widget.initialLng!)
            : const LatLng(13.5127, 2.1124));

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final Widget mapWidget = GoogleMap(
      initialCameraPosition: CameraPosition(
        target: center,
        zoom: _currentZoom,
        tilt: widget.show3DEffect ? 30.0 : 0.0,
      ),
      mapType: MapType.normal,
      style: isDark
          ? GoogleMapsConfig.mapStyleDark
          : GoogleMapsConfig.mapStyleDrebaLight,
      onMapCreated: (controller) {
        _controller = controller;
        if (!_mapController.isCompleted) {
          _mapController.complete(controller);
        }
        if (mounted) {
          setState(() => _mapReady = true);
          if (widget.followCamera && widget.followTarget != null) {
            _followCameraSoft();
          } else {
            _centerMap();
          }
        }
      },
      onTap: widget.onMapTap != null ? _onMapTap : null,
      onLongPress: widget.onMapLongPress != null ? _onMapLongPress : null,
      onCameraMoveStarted: () {
        // Gesture utilisateur → pause temporaire du follow navigation.
        if (widget.followCamera) _onUserCameraGesture();
      },
      onCameraMove: (pos) {
        _currentZoom = pos.zoom;
        _cameraTarget = pos.target;
      },
      myLocationEnabled: widget.showMyLocationButton,
      myLocationButtonEnabled: false,
      zoomControlsEnabled: false,
      webCameraControlEnabled: false,
      webGestureHandling:
          widget.scrollGesturesEnabled || widget.zoomGesturesEnabled
          ? WebGestureHandling.greedy
          : WebGestureHandling.none,
      zoomGesturesEnabled: widget.zoomGesturesEnabled,
      scrollGesturesEnabled: widget.scrollGesturesEnabled,
      tiltGesturesEnabled: widget.scrollGesturesEnabled,
      rotateGesturesEnabled: widget.scrollGesturesEnabled,
      gestureRecognizers:
          widget.scrollGesturesEnabled || widget.zoomGesturesEnabled
          ? <Factory<OneSequenceGestureRecognizer>>{
              Factory<PanGestureRecognizer>(() => PanGestureRecognizer()),
              Factory<ScaleGestureRecognizer>(() => ScaleGestureRecognizer()),
              Factory<TapGestureRecognizer>(() => TapGestureRecognizer()),
            }
          : const <Factory<OneSequenceGestureRecognizer>>{},
      markers: markers,
      polylines: polylines,
      circles: circles,
      minMaxZoomPreference: const MinMaxZoomPreference(10.0, 19.0),
      cameraTargetBounds: CameraTargetBounds(MapBounds.niamey),
    );

    final mapWithRepaint = RepaintBoundary(
      child: SizedBox.expand(child: mapWidget),
    );

    return ConstrainedBox(
      constraints: const BoxConstraints(minWidth: 200, minHeight: 200),
      child: Stack(
        fit: StackFit.expand,
        children: [
          mapWithRepaint,
          if (!_mapReady)
            Positioned.fill(
              child: Container(
                color: Theme.of(context).colorScheme.surfaceContainerLow,
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (!_mapLoadTimedOut) ...[
                          SizedBox(
                            width: 40,
                            height: 40,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.5,
                              color: AppTheme.primaryOrange,
                            ),
                          ),
                          const SizedBox(height: 16),
                          Text(
                            'Chargement de la carte…',
                            style: TextStyle(
                              fontSize: 15,
                              color: Theme.of(
                                context,
                              ).colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ] else ...[
                          Icon(
                            Icons.map_outlined,
                            size: 48,
                            color: Theme.of(context).colorScheme.error,
                          ),
                          const SizedBox(height: 12),
                          Text(
                            'Carte indisponible',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                              color: Theme.of(context).colorScheme.onSurface,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            kIsWeb
                                ? 'Vérifiez que Maps JavaScript API est activée et que dreba.vercel.app est autorisé sur la clé Google Maps.'
                                : 'Impossible de charger Google Maps.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 13,
                              color: Theme.of(
                                context,
                              ).colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          if (widget.showZoomControls ||
              (widget.showMyLocationButton && widget.clientLocation != null))
            Positioned(
              right: 12,
              bottom: 140,
              child: Listener(
                behavior: HitTestBehavior.opaque,
                onPointerDown: (_) {},
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    if (widget.showMyLocationButton &&
                        widget.clientLocation != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Material(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(8),
                          elevation: 4,
                          child: InkWell(
                            onTap: () =>
                                _animateCamera(widget.clientLocation!, 16.0),
                            borderRadius: BorderRadius.circular(8),
                            child: Container(
                              width: 40,
                              height: 40,
                              alignment: Alignment.center,
                              child: const Icon(
                                Icons.my_location,
                                color: AppTheme.primaryOrange,
                                size: 22,
                              ),
                            ),
                          ),
                        ),
                      ),
                    if (widget.showZoomControls) ...[
                      Builder(
                        builder: (ctx) {
                          final scheme = Theme.of(ctx).colorScheme;
                          return Material(
                            color: scheme.surface,
                            borderRadius: BorderRadius.circular(8),
                            elevation: 4,
                            child: InkWell(
                              onTap: _zoomIn,
                              borderRadius: BorderRadius.circular(8),
                              child: Container(
                                width: 40,
                                height: 40,
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Icon(Icons.add, color: scheme.onSurface),
                              ),
                            ),
                          );
                        },
                      ),
                      const SizedBox(height: 8),
                      Builder(
                        builder: (ctx) {
                          final scheme = Theme.of(ctx).colorScheme;
                          return Material(
                            color: scheme.surface,
                            borderRadius: BorderRadius.circular(8),
                            elevation: 4,
                            child: InkWell(
                              onTap: _zoomOut,
                              borderRadius: BorderRadius.circular(8),
                              child: Container(
                                width: 40,
                                height: 40,
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Icon(
                                  Icons.remove,
                                  color: scheme.onSurface,
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ],
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Set<Circle> _buildPulseCircles() {
    if (!widget.animatePulse) return const <Circle>{};
    final circles = <Circle>{};
    final progress = _pulseProgress;

    void addPulse(String idPrefix, LatLng center, Color color) {
      for (var i = 0; i < 3; i++) {
        final t = (progress + i * 0.33) % 1.0;
        final radius = 25.0 + t * 80;
        final opacity = (1 - t) * 0.25;
        circles.add(
          Circle(
            circleId: CircleId('$idPrefix-$i'),
            center: center,
            radius: radius,
            strokeWidth: 2,
            strokeColor: color.withValues(alpha: opacity),
            fillColor: color.withValues(alpha: opacity * 0.2),
          ),
        );
      }
    }

    if (widget.pickupLocation != null) {
      addPulse('pickup', widget.pickupLocation!, AppTheme.accentGold);
      final searchM = widget.searchRadiusMeters;
      if (searchM != null && searchM > 0) {
        circles.add(
          Circle(
            circleId: const CircleId('search_zone'),
            center: widget.pickupLocation!,
            radius: searchM,
            strokeWidth: 2,
            strokeColor: AppTheme.accentGold.withValues(alpha: 0.55),
            fillColor: AppTheme.accentGold.withValues(alpha: 0.07),
          ),
        );
      }
    }
    if (widget.destinationLocation != null) {
      addPulse(
        'destination',
        widget.destinationLocation!,
        AppTheme.primaryOrange,
      );
    }
    // Position client (pin clignotant bleu)
    if (widget.clientLocation != null) {
      addPulse('client', widget.clientLocation!, const Color(0xFF2196F3));
    }

    return circles;
  }

  Future<GoogleMapController?> _getController() async {
    if (_controller != null) return _controller;
    try {
      _controller = await _mapController.future;
      return _controller;
    } catch (_) {
      return null;
    }
  }

  Future<void> _animateCamera(LatLng target, double zoom) async {
    final controller = await _getController();
    if (controller == null) return;
    await controller.animateCamera(
      CameraUpdate.newCameraPosition(
        CameraPosition(target: target, zoom: zoom),
      ),
    );
  }

  Future<void> _zoomIn() async {
    final controller = await _getController();
    if (controller == null) return;
    final target =
        _cameraTarget ??
        widget.pickupLocation ??
        (widget.initialLat != null && widget.initialLng != null
            ? LatLng(widget.initialLat!, widget.initialLng!)
            : const LatLng(13.5127, 2.1124));
    final nextZoom = (_currentZoom + 1).clamp(10.0, 19.0);
    await controller.animateCamera(
      CameraUpdate.newCameraPosition(
        CameraPosition(target: target, zoom: nextZoom),
      ),
    );
  }

  Future<void> _zoomOut() async {
    final controller = await _getController();
    if (controller == null) return;
    final target =
        _cameraTarget ??
        widget.pickupLocation ??
        (widget.initialLat != null && widget.initialLng != null
            ? LatLng(widget.initialLat!, widget.initialLng!)
            : const LatLng(13.5127, 2.1124));
    final nextZoom = (_currentZoom - 1).clamp(10.0, 19.0);
    await controller.animateCamera(
      CameraUpdate.newCameraPosition(
        CameraPosition(target: target, zoom: nextZoom),
      ),
    );
  }

  @override
  void dispose() {
    _pulseTimer?.cancel();
    _pulseTimer = null;
    _webMapTimeout?.cancel();
    _resumeFollowTimer?.cancel();
    _resumeFollowTimer = null;
    super.dispose();
  }
}
