import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../core/services/batch_matching_service.dart';
import '../../../../core/theme/app_theme.dart';

/// Radar concentrique (style apps VTC) — indique une recherche active.
class BookingSearchRadar extends StatefulWidget {
  const BookingSearchRadar({
    super.key,
    this.size = 72,
    this.color,
    this.active = true,
  });

  final double size;
  final Color? color;
  final bool active;

  @override
  State<BookingSearchRadar> createState() => _BookingSearchRadarState();
}

class _BookingSearchRadarState extends State<BookingSearchRadar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2200),
    );
    if (widget.active) _controller.repeat();
  }

  @override
  void didUpdateWidget(BookingSearchRadar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && !_controller.isAnimating) {
      _controller.repeat();
    } else if (!widget.active) {
      _controller.stop();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = widget.color ?? AppTheme.accentGold;
    return SizedBox(
      width: widget.size,
      height: widget.size,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, child) {
          return CustomPaint(
            painter: _RadarPainter(
              progress: _controller.value,
              color: color,
            ),
            child: Center(
              child: Container(
                width: widget.size * 0.28,
                height: widget.size * 0.28,
                decoration: BoxDecoration(
                  color: color,
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: color.withValues(alpha: 0.45),
                      blurRadius: 10,
                      spreadRadius: 2,
                    ),
                  ],
                ),
                child: const Icon(
                  Icons.local_taxi_rounded,
                  color: Colors.white,
                  size: 18,
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _RadarPainter extends CustomPainter {
  _RadarPainter({required this.progress, required this.color});

  final double progress;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final maxR = size.width / 2;

    for (var i = 0; i < 3; i++) {
      final t = (progress + i * 0.33) % 1.0;
      final radius = maxR * (0.35 + t * 0.65);
      final opacity = (1 - t) * 0.55;
      final paint = Paint()
        ..color = color.withValues(alpha: opacity)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2;
      canvas.drawCircle(center, radius, paint);
    }

    final sweep = Paint()
      ..shader = SweepGradient(
        colors: [
          color.withValues(alpha: 0.0),
          color.withValues(alpha: 0.22),
          color.withValues(alpha: 0.0),
        ],
        stops: const [0.0, 0.08, 0.2],
        transform: GradientRotation(progress * 6.28318),
      ).createShader(Rect.fromCircle(center: center, radius: maxR));
    canvas.drawCircle(center, maxR * 0.92, sweep);
  }

  @override
  bool shouldRepaint(_RadarPainter oldDelegate) =>
      oldDelegate.progress != progress;
}

/// Fil d'étapes honnête (pas de faux pourcentage).
class BookingSearchTimeline extends StatelessWidget {
  const BookingSearchTimeline({
    super.key,
    required this.requestSent,
    required this.driversNotified,
    required this.waitingResponse,
    required this.isDark,
    this.driversFound,
  });

  final bool requestSent;
  final bool driversNotified;
  final bool waitingResponse;
  final bool isDark;
  final int? driversFound;

  @override
  Widget build(BuildContext context) {
    final lineColor =
        isDark ? AppTheme.darkBorder : Colors.grey.withValues(alpha: 0.35);
    final notifiedLabel = driversFound != null && driversFound! > 0
        ? '$driversFound chauffeur${driversFound! > 1 ? 's' : ''} à proximité'
        : 'Alerte envoyée aux chauffeurs proches';

    return Column(
      children: [
        _StepRow(
          done: requestSent,
          active: requestSent && !driversNotified,
          title: 'Demande envoyée',
          subtitle: 'Votre course est visible sur le réseau Dréba',
          isDark: isDark,
        ),
        _connector(lineColor, requestSent),
        _StepRow(
          done: driversNotified,
          active: driversNotified && waitingResponse,
          title: 'Chauffeurs contactés',
          subtitle: notifiedLabel,
          isDark: isDark,
        ),
        _connector(lineColor, driversNotified),
        _StepRow(
          done: !waitingResponse && driversNotified,
          active: waitingResponse,
          title: 'En attente d\'acceptation',
          subtitle: 'Le premier chauffeur disponible confirme la course',
          isDark: isDark,
        ),
      ],
    );
  }

  Widget _connector(Color color, bool filled) {
    return Padding(
      padding: const EdgeInsets.only(left: 15),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Container(
          width: 2,
          height: 14,
          color: filled ? AppTheme.primaryGreen.withValues(alpha: 0.5) : color,
        ),
      ),
    );
  }
}

class _StepRow extends StatelessWidget {
  const _StepRow({
    required this.done,
    required this.active,
    required this.title,
    required this.subtitle,
    required this.isDark,
  });

  final bool done;
  final bool active;
  final String title;
  final String subtitle;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final textPrimary = isDark ? Colors.white : const Color(0xFF0F172A);
    final textSecondary =
        isDark ? AppTheme.darkTextSecondary : const Color(0xFF64748B);

    Color dotBg;
    Widget dotChild;
    if (done) {
      dotBg = AppTheme.primaryGreen;
      dotChild = const Icon(Icons.check_rounded, color: Colors.white, size: 14);
    } else if (active) {
      dotBg = AppTheme.accentGold.withValues(alpha: 0.2);
      dotChild = SizedBox(
        width: 14,
        height: 14,
        child: CircularProgressIndicator(
          strokeWidth: 2,
          color: AppTheme.accentGold,
        ),
      );
    } else {
      dotBg = isDark ? AppTheme.darkBorder : Colors.grey.shade200;
      dotChild = const SizedBox.shrink();
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            color: dotBg,
            shape: BoxShape.circle,
            border: active && !done
                ? Border.all(color: AppTheme.accentGold, width: 2)
                : null,
          ),
          alignment: Alignment.center,
          child: dotChild,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: GoogleFonts.inter(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: done || active ? textPrimary : textSecondary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: GoogleFonts.inter(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: textSecondary,
                    height: 1.3,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Overlay plein écran « chauffeur trouvé ».
class BookingDriverFoundOverlay extends StatelessWidget {
  const BookingDriverFoundOverlay({super.key});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.black.withValues(alpha: 0.55),
      child: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 88,
                  height: 88,
                  decoration: BoxDecoration(
                    color: AppTheme.primaryGreen,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: AppTheme.primaryGreen.withValues(alpha: 0.45),
                        blurRadius: 24,
                        spreadRadius: 4,
                      ),
                    ],
                  ),
                  child: const Icon(
                    Icons.check_rounded,
                    color: Colors.white,
                    size: 48,
                  ),
                )
                    .animate()
                    .scale(
                      begin: const Offset(0.6, 0.6),
                      end: const Offset(1, 1),
                      duration: 450.ms,
                      curve: Curves.elasticOut,
                    )
                    .fadeIn(duration: 280.ms),
                const SizedBox(height: 24),
                Text(
                  'Chauffeur trouvé !',
                  textAlign: TextAlign.center,
                  style: GoogleFonts.inter(
                    fontSize: 26,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                    letterSpacing: -0.5,
                  ),
                ).animate().fadeIn(delay: 200.ms, duration: 350.ms),
                const SizedBox(height: 10),
                Text(
                  'Préparation de votre suivi en direct…',
                  textAlign: TextAlign.center,
                  style: GoogleFonts.inter(
                    fontSize: 15,
                    fontWeight: FontWeight.w500,
                    color: Colors.white.withValues(alpha: 0.88),
                  ),
                ).animate().fadeIn(delay: 320.ms, duration: 350.ms),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Overlay pendant l'envoi initial de la demande.
class BookingPublishingOverlay extends StatelessWidget {
  const BookingPublishingOverlay({super.key});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.black.withValues(alpha: 0.35),
      child: Center(
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 40),
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surface,
            borderRadius: BorderRadius.circular(20),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.15),
                blurRadius: 24,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(
                width: 36,
                height: 36,
                child: CircularProgressIndicator(
                  strokeWidth: 3,
                  color: AppTheme.accentGold,
                ),
              ),
              const SizedBox(height: 18),
              Text(
                'Envoi de votre demande',
                style: GoogleFonts.inter(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Vérification et publication sécurisées…',
                textAlign: TextAlign.center,
                style: GoogleFonts.inter(
                  fontSize: 13,
                  color: Colors.grey,
                  height: 1.35,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

String bookingSearchElapsedLabel(int seconds) {
  final m = seconds ~/ 60;
  final s = seconds % 60;
  return '${m.toString()}:${s.toString().padLeft(2, '0')}';
}

String bookingSearchTitle({
  required bool isPublishing,
  required bool showFound,
  BatchMatchingState? state,
}) {
  if (isPublishing) return 'Préparation…';
  if (showFound) return 'C\'est confirmé !';
  final status = state?.status;
  if (status == BatchMatchingStatus.expanding) {
    return 'Zone élargie';
  }
  if (status == BatchMatchingStatus.timeout) {
    return 'Nouvelle tentative';
  }
  if (status == BatchMatchingStatus.accepted) {
    return 'Chauffeur trouvé';
  }
  if (status == BatchMatchingStatus.failed) {
    return 'Toujours en recherche';
  }
  final notified = state?.driversNotified ?? 0;
  if (notified > 0) return 'En attente de réponse';
  return 'Recherche d\'un chauffeur…';
}

String bookingSearchSubtitle({
  required bool isPublishing,
  BatchMatchingState? state,
  required int elapsedSeconds,
  String? fallbackMessage,
}) {
  if (isPublishing) {
    return 'Nous préparons votre course avant de contacter les chauffeurs.';
  }
  if (fallbackMessage != null && fallbackMessage.trim().isNotEmpty) {
    return fallbackMessage;
  }
  final status = state?.status;
  final radius = state?.currentRadius;
  final notified = state?.driversNotified ?? 0;
  final found = state?.driversFound ?? 0;

  if (status == BatchMatchingStatus.expanding && radius != null) {
    return 'Aucune réponse dans ${radius.toStringAsFixed(0)} km — nous élargissons la zone de recherche.';
  }
  if (status == BatchMatchingStatus.timeout) {
    return 'Pas de réponse pour l\'instant. Nouvelle vague de contact (${bookingSearchElapsedLabel(elapsedSeconds)}).';
  }
  if (notified > 0) {
    return '$notified chauffeur${notified > 1 ? 's' : ''} alerté${notified > 1 ? 's' : ''}'
        '${found > 0 ? ', $found identifié${found > 1 ? 's' : ''} à proximité' : ''}.';
  }
  return 'Nous contactons les chauffeurs Dréba disponibles autour de votre point de départ.';
}
