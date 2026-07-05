import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../theme/app_theme.dart';

/// Variante de la timeline : parcours client ou chauffeur.
enum RideTimelineVariant { client, driver }

/// Stepper horizontal unifié pour les écrans de course (client + chauffeur).
class RideTimelineStepper extends StatelessWidget {
  const RideTimelineStepper({
    super.key,
    required this.variant,
    required this.bookingStatus,
    this.rideStatus,
    this.compact = false,
  });

  final RideTimelineVariant variant;
  final String bookingStatus;
  final String? rideStatus;
  final bool compact;

  static List<String> labelsFor(RideTimelineVariant variant) {
    switch (variant) {
      case RideTimelineVariant.client:
        return const [
          'Recherche',
          'Chauffeur',
          'Course',
          'Arrivée',
          'Terminé',
        ];
      case RideTimelineVariant.driver:
        return const [
          'Accepté',
          'Pickup',
          'Course',
          'Paiement',
          'Terminé',
        ];
    }
  }

  /// Index de l'étape active (0-based). Retourne -1 si annulé / rejeté.
  static int activeIndexFor({
    required RideTimelineVariant variant,
    required String bookingStatus,
    String? rideStatus,
  }) {
    if (bookingStatus == 'cancelled' || bookingStatus == 'rejected') {
      return -1;
    }
    if (bookingStatus == 'completed') return 4;

    final status = rideStatus ?? '';

    switch (bookingStatus) {
      case 'pending':
        return 0;
      case 'accepted':
        if (status == 'en_route' || status == 'departed') return 2;
        if (status == 'arrived_destination') return 3;
        return 1;
      case 'in_progress':
        if (status == 'arrived_destination') return 3;
        return 2;
      case 'completing':
        return 3;
      default:
        return 0;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final labels = labelsFor(variant);
    final active = activeIndexFor(
      variant: variant,
      bookingStatus: bookingStatus,
      rideStatus: rideStatus,
    );

    if (active < 0) return const SizedBox.shrink();

    final dotSize = compact ? 8.0 : 10.0;
    final fontSize = compact ? 9.0 : 10.0;
    final lineHeight = compact ? 2.0 : 2.5;
    final mutedColor =
        isDark ? AppTheme.darkTextTertiary : AppTheme.grey500;
    final upcomingColor =
        isDark ? AppTheme.darkBorder : AppTheme.grey300;

    return Padding(
      padding: EdgeInsets.symmetric(horizontal: compact ? 0 : 4),
      child: Row(
        children: List.generate(labels.length * 2 - 1, (index) {
          if (index.isOdd) {
            final stepIndex = index ~/ 2;
            final lineColor = stepIndex < active
                ? AppTheme.primaryOrange
                : upcomingColor;
            return Expanded(
              child: Container(
                height: lineHeight,
                margin: EdgeInsets.only(bottom: compact ? 14 : 16),
                color: lineColor,
              ),
            );
          }

          final stepIndex = index ~/ 2;
          final isDone = stepIndex < active;
          final isCurrent = stepIndex == active;
          final dotColor = isDone || isCurrent
              ? AppTheme.primaryOrange
              : upcomingColor;
          final textColor = isCurrent
              ? AppTheme.primaryOrange
              : isDone
                  ? (isDark ? Colors.white : AppTheme.grey800)
                  : mutedColor;

          return Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  width: isCurrent ? dotSize + 4 : dotSize,
                  height: isCurrent ? dotSize + 4 : dotSize,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: dotColor,
                    border: isCurrent
                        ? Border.all(
                            color: AppTheme.primaryOrange.withOpacity(0.35),
                            width: 3,
                          )
                        : null,
                    boxShadow: isCurrent
                        ? [
                            BoxShadow(
                              color: AppTheme.primaryOrange.withOpacity(0.28),
                              blurRadius: 6,
                              offset: const Offset(0, 2),
                            ),
                          ]
                        : null,
                  ),
                  child: isDone && !compact
                      ? Icon(
                          Icons.check,
                          size: dotSize - 1,
                          color: AppTheme.primaryBlack,
                        )
                      : null,
                ),
                SizedBox(height: compact ? 4 : 6),
                Text(
                  labels[stepIndex],
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.poppins(
                    fontSize: fontSize,
                    fontWeight:
                        isCurrent ? FontWeight.w700 : FontWeight.w500,
                    color: textColor,
                  ),
                ),
              ],
            ),
          );
        }),
      ),
    );
  }
}
