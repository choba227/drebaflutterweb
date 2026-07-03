import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../constants/vehicle_assets.dart';

/// Affiche l'illustration véhicule Dreba (PNG legacy ou SVG kit Figma).
class DrebaVehicleImage extends StatelessWidget {
  const DrebaVehicleImage({
    super.key,
    required this.serviceType,
    this.width,
    this.height,
    this.fit = BoxFit.contain,
    this.fallbackIconSize,
    this.fallbackColor,
  });

  final String? serviceType;
  final double? width;
  final double? height;
  final BoxFit fit;
  final double? fallbackIconSize;
  final Color? fallbackColor;

  @override
  Widget build(BuildContext context) {
    final path = VehicleAssets.illustrationPath(serviceType);
    final fallback = Icon(
      Icons.directions_car_rounded,
      size: fallbackIconSize ?? (width != null ? width! * 0.72 : 28),
      color: fallbackColor ?? Theme.of(context).colorScheme.onSurfaceVariant,
    );

    if (VehicleAssets.isSvgPath(path)) {
      return SvgPicture.asset(
        path,
        width: width,
        height: height,
        fit: fit,
        placeholderBuilder: (_) => fallback,
        semanticsLabel: 'Véhicule $serviceType',
      );
    }

    return Image.asset(
      path,
      width: width,
      height: height,
      fit: fit,
      errorBuilder: (_, __, ___) => fallback,
    );
  }
}
