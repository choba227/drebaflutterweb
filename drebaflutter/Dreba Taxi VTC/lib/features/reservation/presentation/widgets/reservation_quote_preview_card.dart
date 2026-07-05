import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../core/theme/app_theme.dart';

/// Récapitulatif trajet avant passage à l'étape 2 (distance, durée, prix indicatif).
class ReservationQuotePreviewCard extends StatelessWidget {
  const ReservationQuotePreviewCard({
    super.key,
    required this.pickupLabel,
    required this.destinationLabel,
    required this.distanceKm,
    required this.durationMin,
    required this.estimatedPrice,
    required this.isLoading,
  });

  final String pickupLabel;
  final String destinationLabel;
  final double? distanceKm;
  final int? durationMin;
  final double? estimatedPrice;
  final bool isLoading;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cardBg = isDark ? AppTheme.darkCard : const Color(0xFFFFFBF5);
    final borderColor = AppTheme.accentGold.withValues(alpha: isDark ? 0.35 : 0.45);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderColor, width: 1.5),
        boxShadow: [
          BoxShadow(
            color: AppTheme.accentGold.withValues(alpha: 0.1),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.route_rounded, size: 18, color: AppTheme.accentGold),
              const SizedBox(width: 8),
              Text(
                'Aperçu du trajet',
                style: GoogleFonts.poppins(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: theme.colorScheme.onSurface,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          _routeRow(
            icon: Icons.trip_origin,
            iconColor: AppTheme.primaryOrange,
            label: pickupLabel,
            theme: theme,
          ),
          Padding(
            padding: const EdgeInsets.only(left: 11),
            child: Container(
              width: 2,
              height: 14,
              color: AppTheme.grey300,
            ),
          ),
          _routeRow(
            icon: Icons.place_rounded,
            iconColor: AppTheme.accentGold,
            label: destinationLabel,
            theme: theme,
          ),
          const SizedBox(height: 12),
          if (isLoading)
            Row(
              children: [
                const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: AppTheme.primaryOrange,
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  'Calcul de l\'itinéraire…',
                  style: GoogleFonts.poppins(
                    fontSize: 12,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            )
          else ...[
            Row(
              children: [
                _metric(
                  Icons.straighten_rounded,
                  distanceKm != null
                      ? '${distanceKm!.toStringAsFixed(1)} km'
                      : '—',
                  theme,
                ),
                const SizedBox(width: 16),
                _metric(
                  Icons.schedule_rounded,
                  durationMin != null ? '$durationMin min' : '—',
                  theme,
                ),
                const Spacer(),
                Text(
                  estimatedPrice != null
                      ? '~${estimatedPrice!.toStringAsFixed(0)} FCFA'
                      : '—',
                  style: GoogleFonts.poppins(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.primaryBlack,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Prix indicatif (Simple). Le montant final est confirmé à l\'étape suivante.',
              style: GoogleFonts.poppins(
                fontSize: 10,
                color: theme.colorScheme.onSurfaceVariant,
                height: 1.3,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _routeRow({
    required IconData icon,
    required Color iconColor,
    required String label,
    required ThemeData theme,
  }) {
    return Row(
      children: [
        Icon(icon, size: 16, color: iconColor),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: GoogleFonts.poppins(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: theme.colorScheme.onSurface,
            ),
          ),
        ),
      ],
    );
  }

  Widget _metric(IconData icon, String value, ThemeData theme) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: AppTheme.grey600),
        const SizedBox(width: 4),
        Text(
          value,
          style: GoogleFonts.poppins(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: theme.colorScheme.onSurface,
          ),
        ),
      ],
    );
  }
}
