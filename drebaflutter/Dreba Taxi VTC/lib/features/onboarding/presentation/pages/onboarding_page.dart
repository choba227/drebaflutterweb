import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../core/services/notification_service.dart';
import '../../../../core/utils/responsive_helper.dart';
import '../../../../core/widgets/dreba_vehicle_image.dart';

/// Clé pour marquer l'onboarding comme vu (nouveaux utilisateurs uniquement).
const String _kOnboardingCompleted = 'onboarding_completed';

/// Jaune onboarding (maquette #FFC107).
const Color _kOnboardingYellow = Color(0xFFFFC107);
const Color _kOnboardingText = Color(0xFF1A1A1A);
const Color _kOnboardingSubtitle = Color(0xFF4F4F4F);
const Color _kInactiveDot = Color(0xFFD1D1D1);
const Color _kSkylineTint = Color(0xFFFFF8E1);

const int _kOnboardingPageCount = 4;

class _OnboardingSlideData {
  const _OnboardingSlideData({
    required this.titleSpans,
    required this.subtitle,
    required this.illustration,
  });

  final List<InlineSpan> titleSpans;
  final String subtitle;
  final Widget illustration;
}

/// Onboarding 4 écrans — style maquette Dreba.
class OnboardingPage extends StatefulWidget {
  const OnboardingPage({super.key});

  @override
  State<OnboardingPage> createState() => _OnboardingPageState();
}

class _OnboardingPageState extends State<OnboardingPage> {
  final PageController _pageController = PageController();
  int _currentPage = 0;
  bool _isLoading = false;
  bool _permissionsRequested = false;

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  List<_OnboardingSlideData> _slides(double titleSize) {
    final titleStyle = GoogleFonts.poppins(
      fontSize: titleSize,
      fontWeight: FontWeight.w700,
      height: 1.15,
      color: _kOnboardingText,
    );
    final highlightStyle = titleStyle.copyWith(color: _kOnboardingYellow);

    return [
      _OnboardingSlideData(
        titleSpans: [
          TextSpan(text: 'Déplacez-vous\n', style: titleStyle),
          TextSpan(text: 'en toute sécurité\n', style: titleStyle),
          TextSpan(text: 'avec ', style: titleStyle),
          TextSpan(text: 'Dreba', style: highlightStyle),
        ],
        subtitle:
            'Réservez un taxi en quelques secondes et arrivez à destination en toute tranquillité.',
        illustration: const _OnboardingTaxiIllustration(),
      ),
      _OnboardingSlideData(
        titleSpans: [
          TextSpan(text: 'Votre chauffeur\n', style: titleStyle),
          TextSpan(text: 'en quelques\n', style: titleStyle),
          TextSpan(text: 'minutes', style: highlightStyle),
        ],
        subtitle:
            'Un chauffeur proche de vous accepte votre course et arrive rapidement à votre position.',
        illustration: const _OnboardingDriverIllustration(),
      ),
      _OnboardingSlideData(
        titleSpans: [
          TextSpan(text: 'Choisissez\n', style: titleStyle),
          TextSpan(text: 'votre ', style: titleStyle),
          TextSpan(text: 'confort', style: highlightStyle),
        ],
        subtitle:
            'Simple, Standard ou VIP — adaptez chaque trajet à vos besoins et à votre budget.',
        illustration: const _OnboardingCategoriesIllustration(),
      ),
      _OnboardingSlideData(
        titleSpans: [
          TextSpan(text: 'Prêt à\n', style: titleStyle),
          TextSpan(text: 'partir avec\n', style: titleStyle),
          TextSpan(text: 'Dreba', style: highlightStyle),
          TextSpan(text: ' ?', style: titleStyle),
        ],
        subtitle:
            'Activez la localisation et les notifications pour suivre votre course en temps réel.',
        illustration: const _OnboardingReadyIllustration(),
      ),
    ];
  }

  Future<void> _completeOnboarding() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kOnboardingCompleted, true);
    if (!mounted) return;
    context.go('/welcome-choice');
  }

  Future<void> _requestOnboardingPermissions() async {
    if (kIsWeb || _permissionsRequested) return;
    _permissionsRequested = true;

    await NotificationService.initialize(requestPermission: false);

    await Permission.locationWhenInUse.request();
    await Future<void>.delayed(const Duration(milliseconds: 400));

    final isAndroid =
        mounted && Theme.of(context).platform == TargetPlatform.android;
    if (isAndroid) {
      await Permission.notification.request();
    }
    await NotificationService.requestNotificationPermission();
  }

  Future<void> _onContinue() async {
    if (_isLoading) return;

    final isLastPage = _currentPage >= _kOnboardingPageCount - 1;
    if (!isLastPage) {
      await _pageController.nextPage(
        duration: const Duration(milliseconds: 320),
        curve: Curves.easeOutCubic,
      );
      return;
    }

    setState(() => _isLoading = true);
    try {
      await _requestOnboardingPermissions();
      if (!mounted) return;
      await _completeOnboarding();
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final hp = ResponsiveHelper.horizontalPadding(context);
    final titleSize = ResponsiveHelper.isVerySmallScreen(context) ? 28.0 : 32.0;
    final subtitleSize =
        ResponsiveHelper.isVerySmallScreen(context) ? 14.0 : 15.0;
    final slides = _slides(titleSize);

    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(hp, 12, hp, 16),
          child: Column(
            children: [
              Expanded(
                child: PageView.builder(
                  controller: _pageController,
                  itemCount: _kOnboardingPageCount,
                  onPageChanged: (index) => setState(() => _currentPage = index),
                  itemBuilder: (context, index) {
                    final slide = slides[index];
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SizedBox(height: 8),
                        RichText(text: TextSpan(children: slide.titleSpans)),
                        const SizedBox(height: 14),
                        Text(
                          slide.subtitle,
                          style: GoogleFonts.poppins(
                            fontSize: subtitleSize,
                            fontWeight: FontWeight.w400,
                            height: 1.45,
                            color: _kOnboardingSubtitle,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Expanded(
                          child: Center(child: slide.illustration),
                        ),
                      ],
                    );
                  },
                ),
              ),
              _OnboardingPageDots(
                activeIndex: _currentPage,
                count: _kOnboardingPageCount,
              ),
              const SizedBox(height: 28),
              SizedBox(
                width: double.infinity,
                height: ResponsiveHelper.isVerySmallScreen(context) ? 50 : 54,
                child: ElevatedButton(
                  onPressed: _isLoading ? null : _onContinue,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _kOnboardingYellow,
                    foregroundColor: _kOnboardingText,
                    disabledBackgroundColor:
                        _kOnboardingYellow.withValues(alpha: 0.6),
                    elevation: 0,
                    shadowColor: Colors.transparent,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: _isLoading
                      ? const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.2,
                            color: _kOnboardingText,
                          ),
                        )
                      : Text(
                          'Continuer',
                          style: GoogleFonts.poppins(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: _kOnboardingText,
                          ),
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _OnboardingPageDots extends StatelessWidget {
  const _OnboardingPageDots({
    required this.activeIndex,
    required this.count,
  });

  final int activeIndex;
  final int count;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: List.generate(count, (index) {
        final active = index == activeIndex;
        return AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          width: 8,
          height: 8,
          margin: EdgeInsets.only(right: index == count - 1 ? 0 : 8),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: active ? _kOnboardingYellow : _kInactiveDot,
          ),
        );
      }),
    );
  }
}

class _OnboardingIllustrationFrame extends StatelessWidget {
  const _OnboardingIllustrationFrame({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth.clamp(260.0, 360.0);
        final height = width * 0.72;
        return SizedBox(width: width, height: height, child: child);
      },
    );
  }
}

/// Écran 1 — taxi, skyline, épingle.
class _OnboardingTaxiIllustration extends StatelessWidget {
  const _OnboardingTaxiIllustration();

  @override
  Widget build(BuildContext context) {
    return const _OnboardingIllustrationFrame(
      child: CustomPaint(painter: const _TaxiIllustrationPainter()),
    );
  }
}

/// Écran 2 — carte, itinéraire, chauffeur.
class _OnboardingDriverIllustration extends StatelessWidget {
  const _OnboardingDriverIllustration();

  @override
  Widget build(BuildContext context) {
    return const _OnboardingIllustrationFrame(
      child: CustomPaint(painter: const _DriverIllustrationPainter()),
    );
  }
}

/// Écran 3 — catégories Simple / Standard / VIP.
class _OnboardingCategoriesIllustration extends StatelessWidget {
  const _OnboardingCategoriesIllustration();

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth.clamp(260.0, 360.0);
        return SizedBox(
          width: width,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: const [
              _CategoryCard(
                label: 'Simple',
                serviceType: 'SIMPLE',
                color: Color(0xFF757575),
              ),
              SizedBox(height: 12),
              _CategoryCard(
                label: 'Standard',
                serviceType: 'STANDARD',
                color: _kOnboardingYellow,
                highlighted: true,
              ),
              SizedBox(height: 12),
              _CategoryCard(
                label: 'VIP',
                serviceType: 'VIP',
                color: Color(0xFF1A1A1A),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _CategoryCard extends StatelessWidget {
  const _CategoryCard({
    required this.label,
    required this.serviceType,
    required this.color,
    this.highlighted = false,
  });

  final String label;
  final String serviceType;
  final Color color;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
      decoration: BoxDecoration(
        color: highlighted ? color.withValues(alpha: 0.12) : Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: highlighted ? color : const Color(0xFFE8E8E8),
          width: highlighted ? 2 : 1,
        ),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 72,
            height: 42,
            child: DrebaVehicleImage(
              serviceType: serviceType,
              width: 72,
              height: 42,
              fallbackColor: color,
            ),
          ),
          const SizedBox(width: 14),
          Text(
            label,
            style: GoogleFonts.poppins(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: _kOnboardingText,
            ),
          ),
          const Spacer(),
          Icon(
            Icons.check_circle,
            color: highlighted ? color : const Color(0xFFD1D1D1),
            size: 22,
          ),
        ],
      ),
    );
  }
}

/// Écran 4 — localisation + notifications.
class _OnboardingReadyIllustration extends StatelessWidget {
  const _OnboardingReadyIllustration();

  @override
  Widget build(BuildContext context) {
    return const _OnboardingIllustrationFrame(
      child: CustomPaint(painter: const _ReadyIllustrationPainter()),
    );
  }
}

class _TaxiIllustrationPainter extends CustomPainter {
  const _TaxiIllustrationPainter();
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    _drawSkyline(canvas, w, h);
    _drawTaxi(canvas, w, h);
    _drawRouteAndPin(canvas, w, h);
  }

  void _drawSkyline(Canvas canvas, double w, double h) {
    final baseY = h * 0.62;
    final skylinePaint = Paint()..color = _kSkylineTint;

    final buildings = <Rect>[
      Rect.fromLTWH(w * 0.02, baseY - h * 0.14, w * 0.1, h * 0.14),
      Rect.fromLTWH(w * 0.1, baseY - h * 0.2, w * 0.08, h * 0.2),
      Rect.fromLTWH(w * 0.17, baseY - h * 0.11, w * 0.09, h * 0.11),
      Rect.fromLTWH(w * 0.72, baseY - h * 0.16, w * 0.09, h * 0.16),
      Rect.fromLTWH(w * 0.8, baseY - h * 0.1, w * 0.1, h * 0.1),
      Rect.fromLTWH(w * 0.88, baseY - h * 0.18, w * 0.1, h * 0.18),
    ];
    for (final r in buildings) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(r, const Radius.circular(2)),
        skylinePaint,
      );
    }

    final palmPaint = Paint()..color = _kSkylineTint.withValues(alpha: 0.85);
    _drawPalm(canvas, Offset(w * 0.28, baseY), h * 0.12, palmPaint);
    _drawPalm(canvas, Offset(w * 0.64, baseY), h * 0.1, palmPaint);
  }

  void _drawPalm(Canvas canvas, Offset base, double height, Paint paint) {
    final trunk = Path()
      ..moveTo(base.dx, base.dy)
      ..quadraticBezierTo(
        base.dx + 2,
        base.dy - height * 0.55,
        base.dx + 1,
        base.dy - height,
      );
    canvas.drawPath(
      trunk,
      paint..style = PaintingStyle.stroke..strokeWidth = 3,
    );
    for (var i = -2; i <= 2; i++) {
      final leaf = Path()
        ..moveTo(base.dx + 1, base.dy - height)
        ..quadraticBezierTo(
          base.dx + i * 10.0,
          base.dy - height - 8,
          base.dx + i * 14.0,
          base.dy - height + 4,
        );
      canvas.drawPath(leaf, paint..style = PaintingStyle.fill);
    }
  }

  void _drawTaxi(Canvas canvas, double w, double h) {
    final taxiLeft = w * 0.08;
    final taxiBottom = h * 0.78;
    final taxiWidth = w * 0.72;
    final taxiHeight = h * 0.22;

    final bodyPaint = Paint()..color = _kOnboardingYellow;
    final bodyRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(
        taxiLeft,
        taxiBottom - taxiHeight,
        taxiWidth,
        taxiHeight,
      ),
      const Radius.circular(10),
    );
    canvas.drawRRect(bodyRect, bodyPaint);

    final cabinRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(
        taxiLeft + taxiWidth * 0.18,
        taxiBottom - taxiHeight - h * 0.045,
        taxiWidth * 0.52,
        h * 0.08,
      ),
      const Radius.circular(8),
    );
    canvas.drawRRect(cabinRect, bodyPaint);

    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(
          taxiLeft + taxiWidth * 0.38,
          taxiBottom - taxiHeight - h * 0.075,
          taxiWidth * 0.12,
          h * 0.028,
        ),
        const Radius.circular(2),
      ),
      Paint()..color = const Color(0xFF2D2D2D),
    );

    final windowPaint = Paint()..color = const Color(0xFF3A3A3A);
    for (final leftFactor in [0.22, 0.44]) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(
            taxiLeft + taxiWidth * leftFactor,
            taxiBottom - taxiHeight - h * 0.038,
            taxiWidth * (leftFactor == 0.22 ? 0.18 : 0.2),
            h * 0.045,
          ),
          const Radius.circular(3),
        ),
        windowPaint,
      );
    }

    final wheelPaint = Paint()..color = const Color(0xFF1A1A1A);
    final rimPaint = Paint()..color = const Color(0xFFBDBDBD);
    for (final cx in [
      taxiLeft + taxiWidth * 0.22,
      taxiLeft + taxiWidth * 0.72,
    ]) {
      final cy = taxiBottom + h * 0.012;
      canvas.drawCircle(Offset(cx, cy), h * 0.038, wheelPaint);
      canvas.drawCircle(Offset(cx, cy), h * 0.02, rimPaint);
    }
  }

  void _drawRouteAndPin(Canvas canvas, double w, double h) {
    final taxiRoof = Offset(w * 0.42, h * 0.52);
    final pinCenter = Offset(w * 0.78, h * 0.22);

    final routePaint = Paint()
      ..color = const Color(0xFF1A1A1A)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2
      ..strokeCap = StrokeCap.round;

    final route = Path()
      ..moveTo(taxiRoof.dx, taxiRoof.dy)
      ..cubicTo(
        taxiRoof.dx + w * 0.08,
        taxiRoof.dy - h * 0.12,
        pinCenter.dx - w * 0.12,
        pinCenter.dy + h * 0.08,
        pinCenter.dx,
        pinCenter.dy + h * 0.06,
      );
    canvas.drawPath(route, routePaint);
    _drawLocationPin(canvas, pinCenter, h * 0.14);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _DriverIllustrationPainter extends CustomPainter {
  const _DriverIllustrationPainter();
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    final phoneRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(w * 0.18, h * 0.08, w * 0.64, h * 0.84),
      const Radius.circular(22),
    );
    canvas.drawRRect(phoneRect, Paint()..color = const Color(0xFF1A1A1A));
    canvas.drawRRect(
      phoneRect.deflate(3),
      Paint()..color = const Color(0xFFF5F5F5),
    );

    final mapRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(w * 0.22, h * 0.16, w * 0.56, h * 0.62),
      const Radius.circular(14),
    );
    canvas.drawRRect(mapRect, Paint()..color = const Color(0xFFEAF4EA));

    final routePaint = Paint()
      ..color = _kOnboardingYellow
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;

    final route = Path()
      ..moveTo(w * 0.3, h * 0.62)
      ..quadraticBezierTo(w * 0.42, h * 0.42, w * 0.52, h * 0.48)
      ..quadraticBezierTo(w * 0.62, h * 0.54, w * 0.68, h * 0.34);
    canvas.drawPath(route, routePaint);

    _drawLocationPin(canvas, Offset(w * 0.3, h * 0.62), h * 0.08);
    _drawMiniTaxi(canvas, Offset(w * 0.68, h * 0.34), w * 0.12, h * 0.07);

    final clockPaint = Paint()..color = _kOnboardingYellow;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.58, h * 0.2, w * 0.22, h * 0.09),
        const Radius.circular(20),
      ),
      clockPaint,
    );
    final textPainter = TextPainter(
      text: TextSpan(
        text: '3 min',
        style: GoogleFonts.poppins(
          fontSize: h * 0.045,
          fontWeight: FontWeight.w700,
          color: _kOnboardingText,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    textPainter.paint(
      canvas,
      Offset(w * 0.62, h * 0.215),
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _ReadyIllustrationPainter extends CustomPainter {
  const _ReadyIllustrationPainter();
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    final phoneRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(w * 0.24, h * 0.12, w * 0.52, h * 0.72),
      const Radius.circular(20),
    );
    canvas.drawRRect(phoneRect, Paint()..color = const Color(0xFF1A1A1A));
    canvas.drawRRect(
      phoneRect.deflate(3),
      Paint()..color = Colors.white,
    );

    final center = Offset(w * 0.5, h * 0.48);
    canvas.drawCircle(
      center,
      h * 0.12,
      Paint()..color = _kOnboardingYellow.withValues(alpha: 0.18),
    );
    canvas.drawCircle(
      center,
      h * 0.085,
      Paint()..color = _kOnboardingYellow,
    );

    _drawBellIcon(canvas, center, h * 0.05);
    _drawGpsBadge(canvas, Offset(w * 0.18, h * 0.28), h * 0.1);
    _drawNotifBadge(canvas, Offset(w * 0.74, h * 0.3), h * 0.1);

    final dashPaint = Paint()
      ..color = const Color(0xFFBDBDBD)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8;
    canvas.drawLine(Offset(w * 0.26, h * 0.32), Offset(w * 0.42, h * 0.4), dashPaint);
    canvas.drawLine(Offset(w * 0.58, h * 0.4), Offset(w * 0.72, h * 0.34), dashPaint);
  }

  void _drawBellIcon(Canvas canvas, Offset center, double radius) {
    final paint = Paint()
      ..color = _kOnboardingText
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2
      ..strokeCap = StrokeCap.round;

    final bell = Path()
      ..moveTo(center.dx, center.dy - radius * 0.8)
      ..quadraticBezierTo(
        center.dx + radius,
        center.dy - radius * 0.2,
        center.dx + radius * 0.75,
        center.dy + radius * 0.5,
      )
      ..lineTo(center.dx - radius * 0.75, center.dy + radius * 0.5)
      ..quadraticBezierTo(
        center.dx - radius,
        center.dy - radius * 0.2,
        center.dx,
        center.dy - radius * 0.8,
      );
    canvas.drawPath(bell, paint);
    canvas.drawLine(
      Offset(center.dx - radius * 0.35, center.dy + radius * 0.65),
      Offset(center.dx + radius * 0.35, center.dy + radius * 0.65),
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

void _drawLocationPin(Canvas canvas, Offset pinCenter, double pinH) {
  final pinW = pinH * 0.72;
  final pinPath = Path()
    ..moveTo(pinCenter.dx, pinCenter.dy + pinH * 0.42)
    ..cubicTo(
      pinCenter.dx - pinW * 0.55,
      pinCenter.dy + pinH * 0.05,
      pinCenter.dx - pinW * 0.55,
      pinCenter.dy - pinH * 0.35,
      pinCenter.dx,
      pinCenter.dy - pinH * 0.42,
    )
    ..cubicTo(
      pinCenter.dx + pinW * 0.55,
      pinCenter.dy - pinH * 0.35,
      pinCenter.dx + pinW * 0.55,
      pinCenter.dy + pinH * 0.05,
      pinCenter.dx,
      pinCenter.dy + pinH * 0.42,
    )
    ..close();

  canvas.drawPath(pinPath, Paint()..color = _kOnboardingYellow);
  canvas.drawCircle(pinCenter, pinH * 0.13, Paint()..color = Colors.white);
}

void _drawMiniTaxi(Canvas canvas, Offset center, double width, double height) {
  final left = center.dx - width / 2;
  final top = center.dy - height / 2;
  final paint = Paint()..color = _kOnboardingYellow;
  canvas.drawRRect(
    RRect.fromRectAndRadius(
      Rect.fromLTWH(left, top, width, height),
      const Radius.circular(4),
    ),
    paint,
  );
  canvas.drawCircle(Offset(left + width * 0.25, top + height), height * 0.22, Paint()..color = const Color(0xFF1A1A1A));
  canvas.drawCircle(Offset(left + width * 0.75, top + height), height * 0.22, Paint()..color = const Color(0xFF1A1A1A));
}

void _drawGpsBadge(Canvas canvas, Offset center, double size) {
  canvas.drawCircle(center, size, Paint()..color = Colors.white);
  canvas.drawCircle(
    center,
    size,
    Paint()
      ..color = _kOnboardingYellow
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2,
  );
  canvas.drawCircle(center, size * 0.28, Paint()..color = _kOnboardingYellow);
}

void _drawNotifBadge(Canvas canvas, Offset center, double size) {
  canvas.drawCircle(center, size, Paint()..color = Colors.white);
  canvas.drawCircle(
    center,
    size,
    Paint()
      ..color = const Color(0xFF1A1A1A)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2,
  );
  canvas.drawCircle(
    Offset(center.dx + size * 0.45, center.dy - size * 0.45),
    size * 0.22,
    Paint()..color = const Color(0xFFE53935),
  );
}

/// Vérifie si l'onboarding a déjà été vu.
Future<bool> hasCompletedOnboarding() async {
  final prefs = await SharedPreferences.getInstance();
  return prefs.getBool(_kOnboardingCompleted) ?? false;
}
