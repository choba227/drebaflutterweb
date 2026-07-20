import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../theme/app_theme.dart';

/// Timer unifié course : attente gratuite au pickup OU délai d'annulation (grace).
/// Jaune → rouge selon l'urgence.
class RideTimerStatusBanner extends StatelessWidget {
  const RideTimerStatusBanner({
    super.key,
    required this.title,
    required this.subtitle,
    required this.timeLabel,
    required this.urgent,
    this.prominent = false,
    this.isEmpty = false,
  });

  /// Attente gratuite après arrivée chauffeur.
  factory RideTimerStatusBanner.pickupWait({
    Key? key,
    required DateTime? arrivedAt,
    Duration freeWaitDuration = const Duration(minutes: 5),
    bool prominent = false,
  }) {
    if (arrivedAt == null) {
      return const RideTimerStatusBanner(
        title: '',
        subtitle: '',
        timeLabel: '',
        urgent: false,
        isEmpty: true,
      );
    }
    final elapsed = DateTime.now().difference(arrivedAt);
    final freeRemaining = freeWaitDuration - elapsed;
    final inFreeWindow = freeRemaining > Duration.zero;
    final display = inFreeWindow ? freeRemaining : elapsed;
    return RideTimerStatusBanner(
      key: key,
      title: inFreeWindow ? 'Attente gratuite' : 'Temps d\'attente',
      subtitle: inFreeWindow
          ? 'Votre chauffeur vous attend.'
          : 'Rejoignez-le dès que possible.',
      timeLabel: formatDuration(display),
      urgent: !inFreeWindow,
      prominent: prominent,
    );
  }

  /// Délai avant frais d'annulation (après acceptation chauffeur).
  factory RideTimerStatusBanner.acceptanceGrace({
    Key? key,
    required Duration? remaining,
    bool prominent = false,
  }) {
    if (remaining == null) {
      return const RideTimerStatusBanner(
        title: '',
        subtitle: '',
        timeLabel: '',
        urgent: false,
        isEmpty: true,
      );
    }
    final inGrace = remaining > Duration.zero;
    return RideTimerStatusBanner(
      key: key,
      title: inGrace ? 'Annulation sans frais' : 'Délai écoulé',
      subtitle: inGrace
          ? 'Frais possibles après ce délai.'
          : 'Frais 100–300 FCFA · 5 annulations = suspension.',
      timeLabel: formatDuration(inGrace ? remaining : Duration.zero),
      urgent: !inGrace,
      prominent: prominent,
    );
  }

  final String title;
  final String subtitle;
  final String timeLabel;
  final bool urgent;
  final bool prominent;
  final bool isEmpty;

  /// Compatibilité : ancien nom du widget d'attente pickup.
  static String formatDuration(Duration duration) {
    final totalMinutes = duration.inMinutes;
    final seconds = duration.inSeconds.remainder(60).toString().padLeft(2, '0');
    if (totalMinutes >= 60) {
      final hours = duration.inHours;
      final minutes =
          duration.inMinutes.remainder(60).toString().padLeft(2, '0');
      return '$hours:$minutes:$seconds';
    }
    return '${totalMinutes.toString().padLeft(2, '0')}:$seconds';
  }

  static const Color _drebaYellow = Color(0xFFF4C400);

  @override
  Widget build(BuildContext context) {
    if (isEmpty || title.isEmpty) return const SizedBox.shrink();

    // Sheets client force le blanc : garder le timer clair pour le contraste.
    final accent = urgent ? AppTheme.errorRed : _drebaYellow;
    final textOnAccent = urgent ? AppTheme.errorRed : AppTheme.primaryBlack;

    return Container(
      padding: EdgeInsets.all(prominent ? 14 : 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(prominent ? 16 : 14),
        border: Border.all(color: accent.withValues(alpha: 0.45)),
        boxShadow: [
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
            width: prominent ? 44 : 40,
            height: prominent ? 44 : 40,
            decoration: BoxDecoration(
              color: accent.withValues(alpha: urgent ? 0.12 : 0.2),
              shape: BoxShape.circle,
            ),
            child: Icon(
              urgent ? Icons.hourglass_bottom : Icons.timer_outlined,
              color: textOnAccent,
              size: prominent ? 22 : 20,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: GoogleFonts.poppins(
                    fontSize: prominent ? 14 : 13,
                    fontWeight: FontWeight.w700,
                    color: textOnAccent,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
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
            timeLabel,
            style: GoogleFonts.poppins(
              fontSize: prominent ? 26 : 22,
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

/// Alias rétrocompatible pour l'attente au point de prise en charge.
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

  static String formatDuration(Duration duration) =>
      RideTimerStatusBanner.formatDuration(duration);

  @override
  Widget build(BuildContext context) {
    return RideTimerStatusBanner.pickupWait(
      arrivedAt: arrivedAt,
      freeWaitDuration: freeWaitDuration,
      prominent: prominent,
    );
  }
}
