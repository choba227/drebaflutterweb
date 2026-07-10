import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../theme/app_theme.dart';
import '../utils/responsive_helper.dart';

/// Bandeau de phase course unifié client / chauffeur.
class RidePhaseStatusBanner extends StatelessWidget {
  const RidePhaseStatusBanner({
    super.key,
    required this.rideStatus,
    this.forDriver = false,
    this.etaMinutes,
    this.distanceLabel,
    this.compact = false,
  });

  final String? rideStatus;
  final bool forDriver;
  final int? etaMinutes;
  final String? distanceLabel;
  final bool compact;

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
    final isDark = theme.brightness == Brightness.dark;
    final hp = ResponsiveHelper.horizontalPadding(context);
    final br = ResponsiveHelper.borderRadius(context);
    final label = phaseLabel(rideStatus, forDriver: forDriver);
    final icon = phaseIcon(rideStatus);
    final subtitle = _buildSubtitle();

    return Container(
      margin: EdgeInsets.symmetric(horizontal: compact ? 0 : hp),
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 10 : hp,
        vertical: compact ? 8 : hp,
      ),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: isDark
              ? [
                  AppTheme.accentGold.withOpacity(0.22),
                  AppTheme.primaryOrange.withOpacity(0.12),
                ]
              : [
                  AppTheme.accentGold.withOpacity(0.14),
                  AppTheme.accentYellow.withOpacity(0.08),
                ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(br + (compact ? 2 : 8)),
        border: Border.all(
          color: AppTheme.accentGold.withOpacity(isDark ? 0.35 : 0.25),
        ),
      ),
      child: Row(
        children: [
          Container(
            padding: EdgeInsets.all(compact ? 6 : 14),
            decoration: BoxDecoration(
              color: AppTheme.accentGold.withOpacity(0.18),
              borderRadius: BorderRadius.circular(br),
            ),
            child: Icon(
              icon,
              color: AppTheme.accentGold,
              size: compact ? 16 : 26,
            ),
          ),
          SizedBox(width: compact ? 8 : 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  style: GoogleFonts.poppins(
                    fontSize: compact ? 12 : 16,
                    fontWeight: FontWeight.w700,
                    color: theme.colorScheme.onSurface,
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
                      color: theme.colorScheme.onSurface.withValues(
                        alpha: isDark ? 0.86 : 0.72,
                      ),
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
