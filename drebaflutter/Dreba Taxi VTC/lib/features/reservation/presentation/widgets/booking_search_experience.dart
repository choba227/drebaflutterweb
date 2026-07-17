import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../core/services/batch_matching_service.dart';
import '../../../../core/theme/app_theme.dart';

/// Courbes douces type « design engineer » (Emil Kowalski) :
/// ease-out expressif, sans rebond bruyant.
abstract final class BookingSearchMotion {
  static const Curve easeOut = Cubic(0.22, 1.0, 0.36, 1.0);
  static const Curve easeInOut = Cubic(0.45, 0.0, 0.2, 1.0);
  static const Duration breath = Duration(milliseconds: 2800);
  static const Duration ripple = Duration(milliseconds: 3200);
  static const Duration orbit = Duration(milliseconds: 9000);
}

/// Hero de recherche fluide — remplace carte / pins / radar chargé.
///
/// Trois motions intentionnelles uniquement :
/// 1. respiration du noyau
/// 2. ondes concentriques légères
/// 3. arc orbital très discret
class BookingSearchHero extends StatefulWidget {
  const BookingSearchHero({
    super.key,
    this.size = 220,
    this.active = true,
    this.found = false,
  });

  final double size;
  final bool active;
  final bool found;

  @override
  State<BookingSearchHero> createState() => _BookingSearchHeroState();
}

class _BookingSearchHeroState extends State<BookingSearchHero>
    with TickerProviderStateMixin {
  late final AnimationController _breath;
  late final AnimationController _ripple;
  late final AnimationController _orbit;

  @override
  void initState() {
    super.initState();
    _breath = AnimationController(
      vsync: this,
      duration: BookingSearchMotion.breath,
    );
    _ripple = AnimationController(
      vsync: this,
      duration: BookingSearchMotion.ripple,
    );
    _orbit = AnimationController(
      vsync: this,
      duration: BookingSearchMotion.orbit,
    );
  }

  @override
  void didUpdateWidget(BookingSearchHero oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.active != widget.active ||
        oldWidget.found != widget.found) {
      _syncControllers();
    }
  }

  void _syncControllers() {
    final reduceMotion =
        MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    final run = widget.active && !widget.found && !reduceMotion;
    if (run) {
      if (!_breath.isAnimating) _breath.repeat(reverse: true);
      if (!_ripple.isAnimating) _ripple.repeat();
      if (!_orbit.isAnimating) _orbit.repeat();
    } else {
      _breath
        ..stop()
        ..value = widget.found ? 0.5 : _breath.value;
      _ripple
        ..stop()
        ..value = widget.found ? 0 : _ripple.value;
      _orbit.stop();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncControllers();
  }

  @override
  void dispose() {
    _breath.dispose();
    _ripple.dispose();
    _orbit.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = AppTheme.accentGold;
    final coreColor = widget.found
        ? const Color(0xFF22C55E)
        : accent;

    return Semantics(
      label: widget.found
          ? 'Chauffeur trouvé'
          : 'Recherche de chauffeur en cours',
      child: SizedBox(
        width: widget.size,
        height: widget.size,
        child: AnimatedBuilder(
          animation: Listenable.merge([_breath, _ripple, _orbit]),
          builder: (context, _) {
            final breathT = Curves.easeInOutCubic.transform(_breath.value);
            final coreScale = widget.found ? 1.0 : 0.96 + breathT * 0.08;

            return Stack(
              alignment: Alignment.center,
              children: [
                CustomPaint(
                  size: Size.square(widget.size),
                  painter: _SearchAuraPainter(
                    ripple: _ripple.value,
                    orbit: _orbit.value,
                    color: coreColor,
                    isDark: isDark,
                    found: widget.found,
                  ),
                ),
                Transform.scale(
                  scale: coreScale,
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 420),
                    curve: BookingSearchMotion.easeOut,
                    width: widget.size * 0.30,
                    height: widget.size * 0.30,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: widget.found
                            ? const [
                                Color(0xFF34D399),
                                Color(0xFF16A34A),
                              ]
                            : [
                                accent.withValues(alpha: 0.95),
                                const Color(0xFFE09A00),
                              ],
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: coreColor.withValues(
                            alpha: isDark ? 0.35 : 0.28,
                          ),
                          blurRadius: 28,
                          spreadRadius: 2,
                          offset: const Offset(0, 8),
                        ),
                      ],
                    ),
                    child: Icon(
                      widget.found
                          ? Icons.check_rounded
                          : Icons.local_taxi_rounded,
                      color: Colors.white,
                      size: widget.size * 0.13,
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _SearchAuraPainter extends CustomPainter {
  _SearchAuraPainter({
    required this.ripple,
    required this.orbit,
    required this.color,
    required this.isDark,
    required this.found,
  });

  final double ripple;
  final double orbit;
  final Color color;
  final bool isDark;
  final bool found;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final maxR = size.width / 2;

    // Soft ambient disc
    final ambient = Paint()
      ..shader = RadialGradient(
        colors: [
          color.withValues(alpha: isDark ? 0.16 : 0.12),
          color.withValues(alpha: 0.0),
        ],
      ).createShader(Rect.fromCircle(center: center, radius: maxR));
    canvas.drawCircle(center, maxR, ambient);

    if (!found) {
      for (var i = 0; i < 3; i++) {
        final t = (ripple + i / 3) % 1.0;
        final eased = BookingSearchMotion.easeOut.transform(t);
        final radius = maxR * (0.28 + eased * 0.70);
        final opacity = (1.0 - eased) * (isDark ? 0.42 : 0.34);
        final stroke = Paint()
          ..color = color.withValues(alpha: opacity)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6 + (1.0 - eased) * 1.2;
        canvas.drawCircle(center, radius, stroke);
      }

      // Subtle orbital arc
      final arcPaint = Paint()
        ..color = color.withValues(alpha: isDark ? 0.55 : 0.45)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..strokeCap = StrokeCap.round;
      final rect = Rect.fromCircle(center: center, radius: maxR * 0.78);
      final start = orbit * math.pi * 2;
      canvas.drawArc(rect, start, math.pi * 0.42, false, arcPaint);

      final tipPaint = Paint()..color = color.withValues(alpha: 0.85);
      final tip = Offset(
        center.dx + maxR * 0.78 * math.cos(start + math.pi * 0.42),
        center.dy + maxR * 0.78 * math.sin(start + math.pi * 0.42),
      );
      canvas.drawCircle(tip, 3.2, tipPaint);
    } else {
      final ring = Paint()
        ..color = color.withValues(alpha: 0.35)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2;
      canvas.drawCircle(center, maxR * 0.62, ring);
    }
  }

  @override
  bool shouldRepaint(_SearchAuraPainter oldDelegate) =>
      oldDelegate.ripple != ripple ||
      oldDelegate.orbit != orbit ||
      oldDelegate.found != found ||
      oldDelegate.color != color ||
      oldDelegate.isDark != isDark;
}

/// Fond atmosphérique léger (pas de carte) — blobs doux + gradient.
class BookingSearchAtmosphere extends StatefulWidget {
  const BookingSearchAtmosphere({super.key, required this.isDark});

  final bool isDark;

  @override
  State<BookingSearchAtmosphere> createState() =>
      _BookingSearchAtmosphereState();
}

class _BookingSearchAtmosphereState extends State<BookingSearchAtmosphere>
    with SingleTickerProviderStateMixin {
  late final AnimationController _drift;

  @override
  void initState() {
    super.initState();
    _drift = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 14000),
    );
    final reduce =
        WidgetsBinding.instance.platformDispatcher.accessibilityFeatures
            .disableAnimations;
    if (!reduce) _drift.repeat(reverse: true);
  }

  @override
  void dispose() {
    _drift.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final base = widget.isDark
        ? AppTheme.darkScaffold
        : const Color(0xFFF7F4EE);
    final blobA = widget.isDark
        ? AppTheme.accentGold.withValues(alpha: 0.10)
        : AppTheme.accentGold.withValues(alpha: 0.16);
    final blobB = widget.isDark
        ? const Color(0xFF334155).withValues(alpha: 0.35)
        : const Color(0xFFE8EEF7).withValues(alpha: 0.90);

    return AnimatedBuilder(
      animation: _drift,
      builder: (context, _) {
        final t = BookingSearchMotion.easeInOut.transform(_drift.value);
        return DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: widget.isDark
                  ? [AppTheme.darkScaffold, AppTheme.darkSurface]
                  : [base, Colors.white],
            ),
          ),
          child: Stack(
            children: [
              Positioned(
                top: -40 + t * 18,
                right: -30 - t * 12,
                child: _SoftBlob(size: 220, color: blobA),
              ),
              Positioned(
                bottom: 80 - t * 24,
                left: -50 + t * 16,
                child: _SoftBlob(size: 260, color: blobB),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _SoftBlob extends StatelessWidget {
  const _SoftBlob({required this.size, required this.color});

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(
            colors: [color, color.withValues(alpha: 0)],
          ),
        ),
      ),
    );
  }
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
                  curve: BookingSearchMotion.easeOut,
                  height: 3,
                  margin: const EdgeInsets.only(bottom: 22),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(999),
                    color: filled ? AppTheme.primaryGreen : upcomingColor,
                    boxShadow: filled
                        ? [
                            BoxShadow(
                              color: AppTheme.primaryGreen.withValues(
                                alpha: 0.35,
                              ),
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
                style: GoogleFonts.poppins(
                  fontSize: active ? 12.5 : 11.5,
                  fontWeight: active ? FontWeight.w700 : FontWeight.w600,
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
    final upcomingColor = isDark ? AppTheme.darkBorder : Colors.grey.shade300;

    Widget dot = AnimatedContainer(
      duration: const Duration(milliseconds: 380),
      curve: BookingSearchMotion.easeOut,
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

/// Overlay plein écran « chauffeur trouvé » — success motion fluide.
///
/// Séquence intentionnelle (≈1.2s) :
/// 1. fond qui s’assombrit
/// 2. ondes + noyau check
/// 3. titre qui monte en douceur
class BookingDriverFoundOverlay extends StatefulWidget {
  const BookingDriverFoundOverlay({super.key});

  @override
  State<BookingDriverFoundOverlay> createState() =>
      _BookingDriverFoundOverlayState();
}

class _BookingDriverFoundOverlayState extends State<BookingDriverFoundOverlay>
    with TickerProviderStateMixin {
  late final AnimationController _intro;
  late final AnimationController _ripple;
  late final AnimationController _glow;

  late final Animation<double> _backdrop;
  late final Animation<double> _coreScale;
  late final Animation<double> _coreOpacity;
  late final Animation<double> _checkScale;
  late final Animation<double> _titleOpacity;
  late final Animation<Offset> _titleSlide;

  @override
  void initState() {
    super.initState();
    _intro = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    _ripple = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1600),
    );
    _glow = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    );

    _backdrop = CurvedAnimation(
      parent: _intro,
      curve: const Interval(0.0, 0.35, curve: Curves.easeOut),
    );
    _coreScale = Tween<double>(begin: 0.72, end: 1.0).animate(
      CurvedAnimation(
        parent: _intro,
        curve: const Interval(0.12, 0.62, curve: BookingSearchMotion.easeOut),
      ),
    );
    _coreOpacity = CurvedAnimation(
      parent: _intro,
      curve: const Interval(0.10, 0.45, curve: Curves.easeOut),
    );
    _checkScale = Tween<double>(begin: 0.4, end: 1.0).animate(
      CurvedAnimation(
        parent: _intro,
        curve: const Interval(0.28, 0.72, curve: BookingSearchMotion.easeOut),
      ),
    );
    _titleOpacity = CurvedAnimation(
      parent: _intro,
      curve: const Interval(0.42, 0.85, curve: Curves.easeOut),
    );
    _titleSlide = Tween<Offset>(
      begin: const Offset(0, 0.18),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _intro,
        curve: const Interval(0.42, 0.92, curve: BookingSearchMotion.easeOut),
      ),
    );

    final reduce =
        WidgetsBinding.instance.platformDispatcher.accessibilityFeatures
            .disableAnimations;
    if (reduce) {
      _intro.value = 1;
      _ripple.value = 0.55;
      _glow.value = 0.5;
    } else {
      _intro.forward();
      _ripple.repeat();
      _glow.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _intro.dispose();
    _ripple.dispose();
    _glow.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const success = Color(0xFF22C55E);
    const successDeep = Color(0xFF16A34A);

    return AnimatedBuilder(
      animation: Listenable.merge([_intro, _ripple, _glow]),
      builder: (context, _) {
        final glowT = Curves.easeInOut.transform(_glow.value);
        return Material(
          color: Colors.black.withValues(alpha: 0.52 * _backdrop.value),
          child: SafeArea(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 28),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      width: 168,
                      height: 168,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          CustomPaint(
                            size: const Size.square(168),
                            painter: _FoundSuccessAuraPainter(
                              progress: _ripple.value,
                              intro: _intro.value,
                              color: success,
                            ),
                          ),
                          Opacity(
                            opacity: _coreOpacity.value,
                            child: Transform.scale(
                              scale: _coreScale.value *
                                  (0.985 + glowT * 0.03),
                              child: Container(
                                width: 78,
                                height: 78,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  gradient: const LinearGradient(
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                    colors: [success, successDeep],
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: success.withValues(
                                        alpha: 0.28 + glowT * 0.18,
                                      ),
                                      blurRadius: 28 + glowT * 10,
                                      spreadRadius: 2,
                                      offset: const Offset(0, 8),
                                    ),
                                  ],
                                ),
                                child: Transform.scale(
                                  scale: _checkScale.value,
                                  child: const Icon(
                                    Icons.check_rounded,
                                    color: Colors.white,
                                    size: 40,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 22),
                    FadeTransition(
                      opacity: _titleOpacity,
                      child: SlideTransition(
                        position: _titleSlide,
                        child: Column(
                          children: [
                            Text(
                              'Chauffeur trouvé !',
                              textAlign: TextAlign.center,
                              style: GoogleFonts.poppins(
                                fontSize: 28,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                                letterSpacing: -0.5,
                                height: 1.15,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'Connexion avec votre course…',
                              textAlign: TextAlign.center,
                              style: GoogleFonts.poppins(
                                fontSize: 14,
                                fontWeight: FontWeight.w500,
                                color: Colors.white.withValues(alpha: 0.78),
                                height: 1.3,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _FoundSuccessAuraPainter extends CustomPainter {
  _FoundSuccessAuraPainter({
    required this.progress,
    required this.intro,
    required this.color,
  });

  final double progress;
  final double intro;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final maxR = size.width / 2;
    final appear = BookingSearchMotion.easeOut.transform(
      (intro / 0.55).clamp(0.0, 1.0),
    );

    final ambient = Paint()
      ..shader = RadialGradient(
        colors: [
          color.withValues(alpha: 0.22 * appear),
          color.withValues(alpha: 0.0),
        ],
      ).createShader(Rect.fromCircle(center: center, radius: maxR));
    canvas.drawCircle(center, maxR, ambient);

    for (var i = 0; i < 3; i++) {
      final t = (progress + i / 3) % 1.0;
      final eased = BookingSearchMotion.easeOut.transform(t);
      final radius = maxR * (0.30 + eased * 0.68);
      final opacity = (1.0 - eased) * 0.48 * appear;
      final paint = Paint()
        ..color = color.withValues(alpha: opacity)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8 + (1.0 - eased);
      canvas.drawCircle(center, radius, paint);
    }

    final ring = Paint()
      ..color = color.withValues(alpha: 0.35 * appear)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2;
    canvas.drawCircle(center, maxR * 0.42, ring);
  }

  @override
  bool shouldRepaint(_FoundSuccessAuraPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.intro != intro ||
      oldDelegate.color != color;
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
  if (isPublishing) return 'Publication de votre demande';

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
  if ((state?.driversNotified ?? 0) > 0) {
    return 'Les chauffeurs à proximité ont été notifiés';
  }
  return 'Nous contactons les chauffeurs autour de vous';
}
