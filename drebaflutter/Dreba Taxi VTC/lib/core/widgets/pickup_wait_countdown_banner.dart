import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../theme/app_theme.dart';

/// Compte à rebours d'attente gratuite au point de prise en charge (après arrivée chauffeur).
class PickupWaitCountdownBanner extends StatelessWidget {
  const PickupWaitCountdownBanner({
    super.key,
    required this.arrivedAt,
    this.freeWaitDuration = const Duration(minutes: 5),
    this.prominent = false,
  });

  final DateTime? arrivedAt;
  final Duration freeWaitDuration;
  final bool prominent;

  /// Jaune Dreba — aligné sur le sheet « course en cours ».
  static const Color _drebaYellow = Color(0xFFF4C400);

  static String formatDuration(Duration duration) {
    final minutes = duration.inMinutes.remainder(60).toString().padLeft(2, '0');
    final seconds = duration.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

  @override
  Widget build(BuildContext context) {
    if (arrivedAt == null) return const SizedBox.shrink();

    final elapsed = DateTime.now().difference(arrivedAt!);
    final freeRemaining = freeWaitDuration - elapsed;
    final inFreeWindow = freeRemaining > Duration.zero;
    final display = inFreeWindow ? freeRemaining : elapsed;
    final accent = inFreeWindow ? _drebaYellow : AppTheme.errorRed;
    final textOnAccent =
        inFreeWindow ? AppTheme.primaryBlack : AppTheme.errorRed;

    return Container(
      padding: EdgeInsets.all(prominent ? 16 : 12),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: inFreeWindow ? 0.14 : 0.1),
        borderRadius: BorderRadius.circular(prominent ? 18 : 12),
        border: Border.all(color: accent.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.2),
              shape: BoxShape.circle,
            ),
            child: Icon(
              inFreeWindow ? Icons.timer_outlined : Icons.hourglass_bottom,
              color: textOnAccent,
              size: prominent ? 26 : 22,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  inFreeWindow
                      ? 'Temps d\'attente gratuit'
                      : 'Temps d\'attente',
                  style: GoogleFonts.poppins(
                    fontSize: prominent ? 14 : 12,
                    fontWeight: FontWeight.w600,
                    color: textOnAccent,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  inFreeWindow
                      ? 'Votre chauffeur vous attend au point de prise en charge.'
                      : 'Rejoignez votre chauffeur dès que possible.',
                  style: GoogleFonts.poppins(
                    fontSize: prominent ? 12 : 11,
                    color: AppTheme.grey600,
                    height: 1.3,
                  ),
                ),
              ],
            ),
          ),
          Text(
            formatDuration(display),
            style: GoogleFonts.poppins(
              fontSize: prominent ? 28 : 22,
              fontWeight: FontWeight.w800,
              color: textOnAccent,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}
