import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../core/services/notification_service.dart';
import '../../../../core/theme/app_theme.dart';

/// Clé pour marquer l'onboarding comme vu (nouveaux utilisateurs uniquement).
const String _kOnboardingCompleted = 'onboarding_completed';

const String _kOnboardingImage = 'assets/images/onboarding_dreba.png';

/// Onboarding unique — maquette « Déplacez-vous en toute sécurité avec Dreba ».
class OnboardingPage extends StatefulWidget {
  const OnboardingPage({super.key});

  @override
  State<OnboardingPage> createState() => _OnboardingPageState();
}

class _OnboardingPageState extends State<OnboardingPage> {
  bool _isLoading = false;
  bool _permissionsRequested = false;

  Future<void> _completeOnboarding() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kOnboardingCompleted, true);
    if (!mounted) return;
    context.go('/welcome-choice');
  }

  Future<void> _requestOnboardingPermissions() async {
    if (kIsWeb || _permissionsRequested) return;
    _permissionsRequested = true;
    final denied = <String>[];
    final isAndroid =
        mounted && Theme.of(context).platform == TargetPlatform.android;

    await NotificationService.initialize(requestPermission: false);

    final locationStatus = await Permission.locationWhenInUse.request();
    if (!locationStatus.isGranted) {
      denied.add('localisation');
    }

    await Future<void>.delayed(const Duration(milliseconds: 400));

    if (isAndroid) {
      await Permission.notification.request();
    }

    final notificationGranted =
        await NotificationService.requestNotificationPermission();
    if (!notificationGranted) {
      denied.add('notifications');
    }

    if (denied.isNotEmpty && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Autorisations ${denied.join(' et ')} refusées. '
            'Vous pourrez les activer plus tard dans les paramètres.',
          ),
          backgroundColor: AppTheme.errorRed,
        ),
      );
    }
  }

  Future<void> _onContinue() async {
    if (_isLoading) return;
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
    final size = MediaQuery.sizeOf(context);
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    const horizontalMargin = 24.0;
    final buttonHeight = (size.width - horizontalMargin * 2) * 0.155;
    final buttonBottom = bottomInset + 12;

    return Scaffold(
      backgroundColor: Colors.white,
      body: Stack(
        fit: StackFit.expand,
        children: [
          Positioned.fill(
            child: Image.asset(
              _kOnboardingImage,
              fit: BoxFit.cover,
              alignment: Alignment.topCenter,
              errorBuilder: (_, __, ___) => _OnboardingFallback(
                onContinue: _isLoading ? null : _onContinue,
              ),
            ),
          ),
          Positioned(
            left: horizontalMargin,
            right: horizontalMargin,
            bottom: buttonBottom,
            height: buttonHeight.clamp(52.0, 64.0),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: _isLoading ? null : _onContinue,
                borderRadius: BorderRadius.circular(18),
                child: Center(
                  child: _isLoading
                      ? const SizedBox(
                          width: 24,
                          height: 24,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.5,
                            color: AppTheme.primaryBlack,
                          ),
                        )
                      : const SizedBox.expand(),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Repli si l'image maquette est absente — même structure texte / illustration / CTA.
class _OnboardingFallback extends StatelessWidget {
  const _OnboardingFallback({this.onContinue});

  final VoidCallback? onContinue;

  static const Color _drebaYellow = Color(0xFFF5B800);

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final horizontal = width > 440 ? (width - 440) / 2 + 28 : 28.0;

    return ColoredBox(
      color: Colors.white,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(height: MediaQuery.paddingOf(context).top + 24),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: horizontal),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Déplacez-vous',
                  style: GoogleFonts.poppins(
                    fontSize: 34,
                    fontWeight: FontWeight.w700,
                    height: 1.15,
                    color: AppTheme.primaryBlack,
                  ),
                ),
                Text(
                  'en toute sécurité',
                  style: GoogleFonts.poppins(
                    fontSize: 34,
                    fontWeight: FontWeight.w700,
                    height: 1.15,
                    color: AppTheme.primaryBlack,
                  ),
                ),
                RichText(
                  text: TextSpan(
                    style: GoogleFonts.poppins(
                      fontSize: 34,
                      fontWeight: FontWeight.w700,
                      height: 1.15,
                      color: AppTheme.primaryBlack,
                    ),
                    children: const [
                      TextSpan(text: 'avec '),
                      TextSpan(
                        text: 'Dreba',
                        style: TextStyle(color: _drebaYellow),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  'Réservez un taxi en quelques secondes et arrivez à '
                  'destination en toute tranquilité.',
                  style: GoogleFonts.poppins(
                    fontSize: 15,
                    fontWeight: FontWeight.w400,
                    height: 1.45,
                    color: AppTheme.grey600,
                  ),
                ),
              ],
            ),
          ),
          const Spacer(),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List.generate(4, (index) {
              final active = index == 0;
              return Container(
                width: active ? 10 : 8,
                height: active ? 10 : 8,
                margin: const EdgeInsets.symmetric(horizontal: 4),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: active ? _drebaYellow : AppTheme.grey300,
                ),
              );
            }),
          ),
          const SizedBox(height: 28),
          Padding(
            padding: EdgeInsets.fromLTRB(
              horizontal,
              0,
              horizontal,
              MediaQuery.paddingOf(context).bottom + 20,
            ),
            child: SizedBox(
              height: 56,
              width: double.infinity,
              child: ElevatedButton(
                onPressed: onContinue,
                style: ElevatedButton.styleFrom(
                  backgroundColor: _drebaYellow,
                  foregroundColor: AppTheme.primaryBlack,
                  elevation: 0,
                  shadowColor: Colors.transparent,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(18),
                  ),
                ),
                child: Text(
                  'Continuer',
                  style: GoogleFonts.poppins(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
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
