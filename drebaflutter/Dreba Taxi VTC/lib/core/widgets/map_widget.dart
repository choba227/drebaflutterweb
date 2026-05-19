import 'dart:async';

import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../config/google_maps_config.dart';
import '../constants/map_bounds.dart';
import '../services/location_service.dart';
import '../theme/app_theme.dart';

class MapWidget extends StatefulWidget {
  final double? initialLat;
  final double? initialLng;
  final String? markerTitle;
  final Function(double lat, double lng, String address)? onLocationSelected;
  final bool showMyLocationButton;
  final bool showClearButton;

  const MapWidget({
    super.key,
    this.initialLat,
    this.initialLng,
    this.markerTitle,
    this.onLocationSelected,
    this.showMyLocationButton = true,
    this.showClearButton = true,
  });

  @override
  State<MapWidget> createState() => _MapWidgetState();
}

class _MapWidgetState extends State<MapWidget> {
  final Completer<GoogleMapController> _mapController = Completer();
  GoogleMapController? _controller;
  LatLng? _selectedLocation;
  bool _isLoading = false;

  static const LatLng _defaultCenter = LatLng(13.5127, 2.1124);

  @override
  void initState() {
    super.initState();
    if (widget.initialLat != null && widget.initialLng != null) {
      _selectedLocation = LatLng(widget.initialLat!, widget.initialLng!);
    } else {
      _selectedLocation = _defaultCenter;
    }
  }

  Future<void> _onMapTap(LatLng point) async {
    if (!MapBounds.containsPosition(point)) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Veuillez sélectionner une position dans Niamey'),
            backgroundColor: AppTheme.accentGold,
          ),
        );
      }
      return;
    }

    setState(() {
      _selectedLocation = point;
      _isLoading = true;
    });

    // Obtenir l'adresse
    try {
      final address = await LocationService.getAddressFromCoordinates(
        point.latitude,
        point.longitude,
      );

      if (widget.onLocationSelected != null) {
        widget.onLocationSelected!(point.latitude, point.longitude, address);
      }
    } catch (e) {
      debugPrint('Erreur géocodage: $e');
      if (widget.onLocationSelected != null) {
        widget.onLocationSelected!(
          point.latitude,
          point.longitude,
          'Adresse non disponible',
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
    await _animateCamera(point, 16.0);
  }

  Future<void> _useMyLocation() async {
    setState(() => _isLoading = true);

    try {
      final position = await LocationService.getCurrentPosition();
      if (position != null) {
        final point = LatLng(position.latitude, position.longitude);

        if (!MapBounds.containsPosition(point)) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Votre position est hors de Niamey'),
                backgroundColor: AppTheme.accentGold,
              ),
            );
          }
          return;
        }

        setState(() {
          _selectedLocation = point;
          _isLoading = true;
        });

        // Obtenir l'adresse
        try {
          final address = await LocationService.getAddressFromCoordinates(
            point.latitude,
            point.longitude,
          );

          if (widget.onLocationSelected != null) {
            widget.onLocationSelected!(
                point.latitude, point.longitude, address);
          }
        } catch (e) {
          debugPrint('Erreur géocodage: $e');
          if (widget.onLocationSelected != null) {
            widget.onLocationSelected!(
              point.latitude,
              point.longitude,
              'Adresse non disponible',
            );
          }
        } finally {
          if (mounted) {
            setState(() => _isLoading = false);
          }
        }

        // Centrer la carte sur la position
        await _animateCamera(point, 16.0);
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Impossible d\'obtenir votre position'),
              backgroundColor: AppTheme.errorRed,
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Erreur: $e'),
            backgroundColor: AppTheme.errorRed,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  void _clearLocation() {
    setState(() {
      _selectedLocation = null;
    });

    if (widget.onLocationSelected != null) {
      widget.onLocationSelected!(0, 0, '');
    }
  }

  @override
  Widget build(BuildContext context) {
    final center = _selectedLocation ?? _defaultCenter;
    final markers = <Marker>{
      if (_selectedLocation != null)
        Marker(
          markerId: const MarkerId('selected-location'),
          position: _selectedLocation!,
          icon:
              BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueYellow),
        ),
    };

    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Stack(
      children: [
        GoogleMap(
          initialCameraPosition: CameraPosition(target: center, zoom: 13.0),
          minMaxZoomPreference: const MinMaxZoomPreference(10.0, 19.0),
          cameraTargetBounds: CameraTargetBounds(MapBounds.niamey),
          myLocationEnabled: true,
          myLocationButtonEnabled: false,
          zoomControlsEnabled: false,
          rotateGesturesEnabled: false,
          markers: markers,
          mapType: MapType.normal,
          style: isDark
              ? GoogleMapsConfig.mapStyleDark
              : GoogleMapsConfig.mapStyleLightGray,
          onTap: _onMapTap,
          onMapCreated: (controller) {
            _controller = controller;
            if (!_mapController.isCompleted) {
              _mapController.complete(controller);
            }
          },
        ),
        if (_isLoading)
          const Center(
            child: CircularProgressIndicator(),
          ),
        // Boutons de contrôle
        Positioned(
          bottom: 16,
          right: 16,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (widget.showMyLocationButton)
                FloatingActionButton.small(
                  onPressed: _useMyLocation,
                  backgroundColor: AppTheme.accentGold,
                  child: const Icon(Icons.my_location, color: Colors.white),
                ),
              if (widget.showMyLocationButton && widget.showClearButton)
                const SizedBox(height: 8),
              if (widget.showClearButton && _selectedLocation != null)
                FloatingActionButton.small(
                  onPressed: _clearLocation,
                  backgroundColor: AppTheme.errorRed,
                  child: const Icon(Icons.clear, color: Colors.white),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _animateCamera(LatLng target, double zoom) async {
    GoogleMapController? controller = _controller;
    if (controller == null) {
      try {
        controller = await _mapController.future;
      } catch (_) {}
    }
    if (controller == null) return;
    await controller.animateCamera(
      CameraUpdate.newCameraPosition(
        CameraPosition(target: target, zoom: zoom),
      ),
    );
  }

  @override
  void dispose() {
    super.dispose();
  }
}
