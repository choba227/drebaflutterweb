import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../theme/app_theme.dart';
import '../utils/responsive_helper.dart';

/// Bandeau de phase course unifié client / chauffeur — style neutre Uber.
class RidePhaseStatusBanner extends StatelessWidget {
  const RidePhaseStatusBanner({
    super.key,
    required this.rideStatus,
    this.forDriver = false,
    this.etaMinutes,
    this.distanceLabel,
    this.compact = false,
    /// Forcer le thème clair (sheets client blancs même si l'app est en dark).
    this.forceLight = false,
  });

  final String? rideStatus;
  final bool forDriver;
  final int? etaMinutes;
  final String? distanceLabel;
  final bool compact;
  final bool forceLight;

  static String phaseLabel(String? status, {bool forDriver = false}) {
    switch (status ?? '') {
      case 'driver_approaching':
        return forDriver ? 'Récupérer le client' : 'Votre chauffeur arrive';
      case 'arrived':
      case 'driver_arrived':
        return forDriver
            ? 'En attente du client'
            : 'Votre chauffeur vous attend';
      case 'departed':
        return forDriver ? 'Départ enregistré' : 'Course démarrée';
      case 'en_route':
        return forDriver ? 'Direction destination' : 'Direction destination';
      case 'arrived_destination':
        return forDriver ? 'Course terminée' : 'Vous êtes arrivé';
      default:
        return 'Course en cours';
    }
  }

  static IconData phaseIcon(String? status) {
    switch (status ?? '') {
      case 'driver_approaching':
        return Icons.navigation_rounded;
      case 'arrived':
      case 'driver_arrived':
        return Icons.person_pin_circle_rounded;
      case 'departed':
      case 'en_route':
        return Icons.route_rounded;
      case 'arrived_destination':
        return Icons.flag_rounded;
      default:
        return Icons.local_taxi_rounded;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark =
        !forceLight && theme.brightness == Brightness.dark;
    final hp = ResponsiveHelper.horizontalPadding(context);
    final br = ResponsiveHelper.borderRadius(context);
    final label = phaseLabel(rideStatus, forDriver: forDriver);
    final icon = phaseIcon(rideStatus);
    final subtitle = _buildSubtitle();
    final surface = isDark ? AppTheme.darkCard : Colors.white;
    final border = isDark ? AppTheme.darkBorder : AppTheme.grey200;
    final titleColor =
        isDark ? theme.colorScheme.onSurface : AppTheme.primaryBlack;
    final subtitleColor =
        isDark ? AppTheme.darkTextSecondary : AppTheme.grey600;

    return Container(
      margin: EdgeInsets.symmetric(horizontal: compact ? 0 : hp),
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 10 : 14,
        vertical: compact ? 8 : 12,
      ),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(br + (compact ? 2 : 4)),
        border: Border.all(color: border),
        boxShadow: isDark || compact
            ? null
            : [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.05),
                  blurRadius: 12,
                  offset: const Offset(0, 3),
                ),
              ],
      ),
      child: Row(
        children: [
          Container(
            width: compact ? 32 : 40,
            height: compact ? 32 : 40,
            decoration: const BoxDecoration(
              color: AppTheme.primaryBlack,
              shape: BoxShape.circle,
            ),
            child: Icon(
              icon,
              color: Colors.white,
              size: compact ? 16 : 20,
            ),
          ),
          SizedBox(width: compact ? 8 : 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  style: GoogleFonts.poppins(
                    fontSize: compact ? 12 : 15,
                    fontWeight: FontWeight.w700,
                    color: titleColor,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 1),
                  Text(
                    subtitle,
                    style: GoogleFonts.poppins(
                      fontSize: compact ? 10 : 12,
                      color: subtitleColor,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  String? _buildSubtitle() {
    final parts = <String>[];
    if (etaMinutes != null && etaMinutes! > 0) {
      parts.add('~$etaMinutes min');
    }
    if (distanceLabel != null && distanceLabel!.isNotEmpty) {
      parts.add(distanceLabel!);
    }
    if (parts.isEmpty) return null;
    return parts.join(' · ');
  }
}
