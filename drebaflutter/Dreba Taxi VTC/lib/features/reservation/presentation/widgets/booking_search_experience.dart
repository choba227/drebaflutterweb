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

/// Fil d'étapes horizontal animé — titres seuls, progression visuelle.
class BookingSearchTimeline extends StatefulWidget {
  const BookingSearchTimeline({
    super.key,
    required this.isPublishing,
    required this.requestSent,
    required this.driversNotified,
    required this.waitingResponse,
    required this.isDark,
  });

  final bool isPublishing;
  final bool requestSent;
  final bool driversNotified;
  final bool waitingResponse;
  final bool isDark;

  @override
  State<BookingSearchTimeline> createState() => _BookingSearchTimelineState();
}

class _BookingSearchTimelineState extends State<BookingSearchTimeline>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulseController;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  int get _activeIndex {
    if (widget.isPublishing) return 0;
    if (widget.requestSent && !widget.driversNotified) return 1;
    if (widget.waitingResponse) return 2;
    if (widget.driversNotified) return 2;
    return 0;
  }

  bool _isDone(int index) {
    switch (index) {
      case 0:
        return widget.requestSent && !widget.isPublishing;
      case 1:
        return widget.driversNotified;
      case 2:
        return widget.driversNotified && !widget.waitingResponse;
      default:
        return false;
    }
  }

  @override
  Widget build(BuildContext context) {
    const steps = [
      'Demande envoyée',
      'Chauffeurs contactés',
      'En attente',
    ];

    return Column(
      children: [
        Row(
          children: List.generate(steps.length * 2 - 1, (index) {
            if (index.isOdd) {
              final leftStep = index ~/ 2;
              final filled = _isDone(leftStep);
              final upcomingColor = widget.isDark
                  ? AppTheme.darkBorder
                  : Colors.grey.withValues(alpha: 0.28);
              return Expanded(
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 450),
                  curve: Curves.easeOutCubic,
                  height: 3,
                  margin: const EdgeInsets.only(bottom: 22),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(999),
                    color: filled
                        ? AppTheme.primaryGreen
                        : upcomingColor,
                    boxShadow: filled
                        ? [
                            BoxShadow(
                              color: AppTheme.primaryGreen
                                  .withValues(alpha: 0.35),
                              blurRadius: 6,
                              spreadRadius: 0,
                            ),
                          ]
                        : null,
                  ),
                ),
              );
            }

            final stepIndex = index ~/ 2;
            final done = _isDone(stepIndex);
            final active = stepIndex == _activeIndex && !done;
            return Expanded(
              child: _ProgressDot(
                done: done,
                active: active,
                isDark: widget.isDark,
                pulse: active ? _pulseController : null,
              ),
            );
          }),
        ),
        Row(
          children: List.generate(steps.length, (index) {
            final done = _isDone(index);
            final active = index == _activeIndex && !done;
            final textPrimary =
                widget.isDark ? Colors.white : const Color(0xFF0F172A);
            final textSecondary = widget.isDark
                ? AppTheme.darkTextSecondary
                : const Color(0xFF64748B);

            return Expanded(
              child: AnimatedDefaultTextStyle(
                duration: const Duration(milliseconds: 320),
                curve: Curves.easeOut,
                style: GoogleFonts.inter(
                  fontSize: active ? 12.5 : 11.5,
                  fontWeight: active ? FontWeight.w800 : FontWeight.w600,
                  color: done || active ? textPrimary : textSecondary,
                  height: 1.2,
                ),
                child: Text(
                  steps[index],
                  textAlign: TextAlign.center,
                  maxLines: 2,
                ),
              ),
            );
          }),
        ),
      ],
    );
  }
}

class _ProgressDot extends StatelessWidget {
  const _ProgressDot({
    required this.done,
    required this.active,
    required this.isDark,
    this.pulse,
  });

  final bool done;
  final bool active;
  final bool isDark;
  final Animation<double>? pulse;

  @override
  Widget build(BuildContext context) {
    final upcomingColor =
        isDark ? AppTheme.darkBorder : Colors.grey.shade300;

    Widget dot = AnimatedContainer(
      duration: const Duration(milliseconds: 380),
      curve: Curves.easeOutCubic,
      width: active ? 18 : 14,
      height: active ? 18 : 14,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: done
            ? AppTheme.primaryGreen
            : active
                ? AppTheme.accentGold
                : upcomingColor,
        border: active
            ? Border.all(
                color: AppTheme.accentGold.withValues(alpha: 0.45),
                width: 3,
              )
            : null,
        boxShadow: active
            ? [
                BoxShadow(
                  color: AppTheme.accentGold.withValues(alpha: 0.4),
                  blurRadius: 10,
                  spreadRadius: 1,
                ),
              ]
            : done
                ? [
                    BoxShadow(
                      color: AppTheme.primaryGreen.withValues(alpha: 0.35),
                      blurRadius: 8,
                    ),
                  ]
                : null,
      ),
      child: done
          ? const Icon(Icons.check_rounded, color: Colors.white, size: 11)
          : active
              ? Center(
                  child: Container(
                    width: 6,
                    height: 6,
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                    ),
                  ),
                )
              : null,
    );

    if (pulse != null) {
      dot = AnimatedBuilder(
        animation: pulse!,
        builder: (context, child) {
          return Transform.scale(
            scale: 1.0 + pulse!.value * 0.12,
            child: child,
          );
        },
        child: dot,
      );
    }

    return Column(
      children: [
        dot,
        const SizedBox(height: 8),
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
            child: Text(
              'Chauffeur trouvé !',
              textAlign: TextAlign.center,
              style: GoogleFonts.inter(
                fontSize: 28,
                fontWeight: FontWeight.w800,
                color: Colors.white,
                letterSpacing: -0.5,
              ),
            )
                .animate()
                .fadeIn(duration: 280.ms)
                .scale(
                  begin: const Offset(0.92, 0.92),
                  end: const Offset(1, 1),
                  duration: 420.ms,
                  curve: Curves.easeOutCubic,
                ),
          ),
        ),
      ),
    );
  }
}

/// Overlay minimal pendant l'envoi initial (intégré au flux modal).
class BookingPublishingOverlay extends StatelessWidget {
  const BookingPublishingOverlay({super.key});

  @override
  Widget build(BuildContext context) {
    return const SizedBox.shrink();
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
  if (isPublishing) return 'Envoi en cours…';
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
  return 'Recherche en cours…';
}

String? bookingSearchSubtitle({
  required bool isPublishing,
  BatchMatchingState? state,
  required int elapsedSeconds,
  String? fallbackMessage,
}) {
  if (isPublishing) return null;

  final status = state?.status;
  final radius = state?.currentRadius;

  if (status == BatchMatchingStatus.expanding && radius != null) {
    return 'Élargissement à ${radius.toStringAsFixed(0)} km';
  }
  if (status == BatchMatchingStatus.timeout) {
    return 'Relance (${bookingSearchElapsedLabel(elapsedSeconds)})';
  }
  if (fallbackMessage != null &&
      fallbackMessage.trim().isNotEmpty &&
      status == BatchMatchingStatus.failed) {
    return fallbackMessage.trim();
  }
  return null;
}
