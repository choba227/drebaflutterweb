import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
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
const Color _kPanelSurface = Color(0xFFF7F8FA);

const int _kOnboardingPageCount = 3;

class _OnboardingSlideData {
  const _OnboardingSlideData({
    required this.titleSpans,
    required this.subtitle,
    required this.body,
    this.scrollableBody = false,
  });

  final List<InlineSpan> titleSpans;
  final String subtitle;
  final Widget body;
  final bool scrollableBody;
}

/// Onboarding 3 écrans — illustrations vectorielles + configuration finale.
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
        body: const _OnboardingSvgHero(
          assetPath: 'assets/images/onboarding_city_taxi.svg',
        ),
      ),
      _OnboardingSlideData(
        titleSpans: [
          TextSpan(text: 'Votre chauffeur\n', style: titleStyle),
          TextSpan(text: 'en quelques\n', style: titleStyle),
          TextSpan(text: 'minutes', style: highlightStyle),
        ],
        subtitle:
            'Un chauffeur proche de vous accepte votre course et arrive rapidement à votre position.',
        body: const _OnboardingImageHero(
          assetPath: 'assets/images/onboarding_taxi_passenger.png',
        ),
      ),
      _OnboardingSlideData(
        titleSpans: [
          TextSpan(text: 'Prêt à\n', style: titleStyle),
          TextSpan(text: 'partir avec\n', style: titleStyle),
          TextSpan(text: 'Dreba', style: highlightStyle),
          TextSpan(text: ' ?', style: titleStyle),
        ],
        subtitle:
            'Choisissez votre confort et activez les autorisations pour une expérience fluide.',
        scrollableBody: true,
        body: const _OnboardingSetupPanel(),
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
    final subtitleSize = ResponsiveHelper.isVerySmallScreen(context)
        ? 14.0
        : 15.0;
    final slides = _slides(titleSize);
    final isLastPage = _currentPage >= _kOnboardingPageCount - 1;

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
                  onPageChanged: (index) =>
                      setState(() => _currentPage = index),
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
                        const SizedBox(height: 12),
                        Expanded(
                          child: slide.scrollableBody
                              ? slide.body
                              : Center(child: slide.body),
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
                    disabledBackgroundColor: _kOnboardingYellow.withValues(
                      alpha: 0.6,
                    ),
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
                          isLastPage ? 'Commencer' : 'Continuer',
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
  const _OnboardingPageDots({required this.activeIndex, required this.count});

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
          curve: Curves.easeOutCubic,
          width: active ? 22 : 8,
          height: 8,
          margin: EdgeInsets.only(right: index == count - 1 ? 0 : 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            color: active ? _kOnboardingYellow : _kInactiveDot,
          ),
        );
      }),
    );
  }
}

/// Illustration PNG maquette, responsive.
class _OnboardingImageHero extends StatelessWidget {
  const _OnboardingImageHero({required this.assetPath});

  final String assetPath;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final maxW = constraints.maxWidth;
        final width = (maxW * 0.98).clamp(260.0, 360.0);
        return Align(
          alignment: Alignment.bottomCenter,
          child: Image.asset(
            assetPath,
            width: width,
            fit: BoxFit.contain,
            alignment: Alignment.bottomCenter,
            filterQuality: FilterQuality.high,
          ),
        );
      },
    );
  }
}

/// Illustration SVG centrée, responsive (style apps VTC).
class _OnboardingSvgHero extends StatelessWidget {
  const _OnboardingSvgHero({required this.assetPath});

  final String assetPath;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final maxW = constraints.maxWidth;
        final size = (maxW * 0.92).clamp(240.0, 318.0);
        return SvgPicture.asset(
          assetPath,
          width: size,
          height: size,
          fit: BoxFit.contain,
        );
      },
    );
  }
}

/// Écran 3 — catégories + autorisations (moderne, scrollable).
class _OnboardingSetupPanel extends StatelessWidget {
  const _OnboardingSetupPanel();

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      physics: const BouncingScrollPhysics(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Nos catégories',
            style: GoogleFonts.poppins(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: _kOnboardingSubtitle,
              letterSpacing: 0.3,
            ),
          ),
          const SizedBox(height: 10),
          const _CategoryCard(
            label: 'Simple',
            description: 'Économique et efficace',
            serviceType: 'SIMPLE',
            color: Color(0xFF757575),
          ),
          const SizedBox(height: 10),
          const _CategoryCard(
            label: 'Standard',
            description: 'Le meilleur rapport qualité-prix',
            serviceType: 'STANDARD',
            color: _kOnboardingYellow,
            highlighted: true,
          ),
          const SizedBox(height: 10),
          const _CategoryCard(
            label: 'VIP',
            description: 'Confort premium',
            serviceType: 'VIP',
            color: Color(0xFF1A1A1A),
          ),
          const SizedBox(height: 22),
          Text(
            'Autorisations recommandées',
            style: GoogleFonts.poppins(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: _kOnboardingSubtitle,
              letterSpacing: 0.3,
            ),
          ),
          const SizedBox(height: 10),
          const _PermissionPreviewCard(
            icon: Icons.location_on_rounded,
            iconColor: Color(0xFF2E7D32),
            iconBg: Color(0xFFE8F5E9),
            title: 'Localisation',
            subtitle: 'Suivre le chauffeur et votre trajet en temps réel',
          ),
          const SizedBox(height: 10),
          const _PermissionPreviewCard(
            icon: Icons.notifications_active_rounded,
            iconColor: Color(0xFFE65100),
            iconBg: Color(0xFFFFF3E0),
            title: 'Notifications',
            subtitle: 'Alertes course, arrivée et confirmation de paiement',
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: _kOnboardingYellow.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: _kOnboardingYellow.withValues(alpha: 0.35),
              ),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.info_outline_rounded,
                  size: 20,
                  color: _kOnboardingYellow.withValues(alpha: 0.95),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Les autorisations seront demandées au moment de commencer.',
                    style: GoogleFonts.poppins(
                      fontSize: 12,
                      height: 1.4,
                      color: _kOnboardingText.withValues(alpha: 0.85),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CategoryCard extends StatelessWidget {
  const _CategoryCard({
    required this.label,
    required this.description,
    required this.serviceType,
    required this.color,
    this.highlighted = false,
  });

  final String label;
  final String description;
  final String serviceType;
  final Color color;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: highlighted ? color.withValues(alpha: 0.1) : _kPanelSurface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: highlighted ? color : const Color(0xFFE8EAED),
          width: highlighted ? 1.8 : 1,
        ),
        boxShadow: highlighted
            ? [
                BoxShadow(
                  color: color.withValues(alpha: 0.18),
                  blurRadius: 14,
                  offset: const Offset(0, 4),
                ),
              ]
            : null,
      ),
      child: Row(
        children: [
          Container(
            width: 88,
            height: 56,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(10),
            ),
            alignment: Alignment.center,
            child: Transform.scale(
              scale: serviceType == 'simple' ? 1.16 : 1.10,
              child: DrebaVehicleImage(
                serviceType: serviceType,
                width: 78,
                height: 46,
                fallbackColor: color,
              ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: GoogleFonts.poppins(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: _kOnboardingText,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  description,
                  style: GoogleFonts.poppins(
                    fontSize: 12,
                    color: _kOnboardingSubtitle,
                  ),
                ),
              ],
            ),
          ),
          Icon(
            highlighted ? Icons.star_rounded : Icons.check_circle_outline,
            color: highlighted ? color : const Color(0xFFD1D1D1),
            size: 22,
          ),
        ],
      ),
    );
  }
}

class _PermissionPreviewCard extends StatelessWidget {
  const _PermissionPreviewCard({
    required this.icon,
    required this.iconColor,
    required this.iconBg,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final Color iconColor;
  final Color iconBg;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _kPanelSurface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE8EAED)),
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: iconBg,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: iconColor, size: 24),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: GoogleFonts.poppins(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: _kOnboardingText,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: GoogleFonts.poppins(
                    fontSize: 12,
                    height: 1.35,
                    color: _kOnboardingSubtitle,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Vérifie si l'onboarding a déjà été vu.
Future<bool> hasCompletedOnboarding() async {
  final prefs = await SharedPreferences.getInstance();
  return prefs.getBool(_kOnboardingCompleted) ?? false;
}
