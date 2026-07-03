import 'dart:async';

import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../services/location_service.dart';
import '../theme/app_theme.dart';
import '../constants/map_bounds.dart';
import 'modern_map_widget.dart';

/// Sélecteur de point sur carte — Google Maps + pin A style Uber.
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

    try {
      final address = await LocationService.getAddressFromCoordinates(
        point.latitude,
        point.longitude,
      );

      widget.onLocationSelected?.call(point.latitude, point.longitude, address);
    } catch (e) {
      debugPrint('Erreur géocodage: $e');
      widget.onLocationSelected?.call(
        point.latitude,
        point.longitude,
        'Adresse non disponible',
      );
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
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

        try {
          final address = await LocationService.getAddressFromCoordinates(
            point.latitude,
            point.longitude,
          );

          widget.onLocationSelected?.call(
            point.latitude,
            point.longitude,
            address,
          );
        } catch (e) {
          debugPrint('Erreur géocodage: $e');
          widget.onLocationSelected?.call(
            point.latitude,
            point.longitude,
            'Adresse non disponible',
          );
        } finally {
          if (mounted) {
            setState(() => _isLoading = false);
          }
        }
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

    widget.onLocationSelected?.call(0, 0, '');
  }

  @override
  Widget build(BuildContext context) {
    final center = _selectedLocation ?? _defaultCenter;

    return Stack(
      children: [
        ModernMapWidget(
          initialLat: center.latitude,
          initialLng: center.longitude,
          pickupLocation: _selectedLocation,
          onMapTap: _onMapTap,
          show3DEffect: false,
          showMyLocationButton: false,
          showZoomControls: false,
          animatePulse: _selectedLocation != null,
        ),
        if (_isLoading)
          const Center(
            child: CircularProgressIndicator(),
          ),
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
}
