import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../../core/theme/app_theme.dart';

/// Page affichée juste après l'onboarding.
/// Layout selon specs: welcome_scr 356.5x276, text 127x97, cta_primary/seconda 362x54.
/// Couleur CTA: #EDAE10 (orange/doré).
class WelcomeChoicePage extends StatelessWidget {
  const WelcomeChoicePage({super.key});

  static const Color _ctaColor = Color(0xFFEDAE10); // #EDAE10

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final bgColor = theme.scaffoldBackgroundColor;
    final titleColor = theme.colorScheme.onSurface;
    final subtitleColor =
        isDark ? AppTheme.darkTextSecondary : AppTheme.grey600;

    final mediaQuery = MediaQuery.of(context);
    final size = mediaQuery.size;
    final textScale = mediaQuery.textScaler.scale(1.0);
    final isLargeText = textScale > 1.18;
    final scaleW = size.width / 393;
    final contentWidth = (362 * scaleW).clamp(320.0, size.width - 32);
    final imgWidth = (356.5 * scaleW).clamp(300.0, size.width - 36);
    final imgHeight = 276 * imgWidth / 356.5;
    final horizontalPadding =
        ((size.width - contentWidth) / 2).clamp(16.0, 24.0);

    return Scaffold(
      key: const ValueKey('welcome_choice_page'),
      backgroundColor: bgColor,
      body: Container(
        color: bgColor,
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              return SingleChildScrollView(
                padding:
                    EdgeInsets.only(bottom: mediaQuery.padding.bottom + 20),
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: constraints.maxHeight),
                  child: Column(
                    children: [
                      SizedBox(height: isLargeText ? 16 : 24),
                      // Illustration choix de compte (responsive)
                      SizedBox(
                        width: imgWidth,
                        height: imgHeight,
                        child: Center(
                          child: Image.asset(
                            'assets/icons/account_choice_image.png',
                            fit: BoxFit.contain,
                            errorBuilder: (_, __, ___) => Image.asset(
                              'assets/icons/Logo_dreba.png',
                              fit: BoxFit.contain,
                              errorBuilder: (_, __, ___) => Icon(
                                Icons.directions_car_rounded,
                                size: 80,
                                color: _ctaColor,
                              ),
                            ),
                          ),
                        ),
                      ),
                      SizedBox(height: isLargeText ? 16 : 24),
                      // Texte adaptable (évite l'overflow en grande police)
                      Padding(
                        padding:
                            EdgeInsets.symmetric(horizontal: horizontalPadding),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              'DREBA',
                              style: GoogleFonts.poppins(
                                fontSize: 28,
                                fontWeight: FontWeight.w800,
                                color: titleColor,
                                letterSpacing: 1.2,
                              ),
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'Choisissez votre profil',
                              style: GoogleFonts.poppins(
                                fontSize: 14,
                                fontWeight: FontWeight.w500,
                                color: subtitleColor,
                              ),
                              textAlign: TextAlign.center,
                            ),
                          ],
                        ),
                      ),
                      SizedBox(height: isLargeText ? 20 : 28),
                      // cta_primary: 362x54, filled #EDAE10
                      Padding(
                        padding:
                            EdgeInsets.symmetric(horizontal: horizontalPadding),
                        child: SizedBox(
                          width: double.infinity,
                          height: 54,
                          child: ElevatedButton(
                            onPressed: () => context.push('/client-login'),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: theme.colorScheme.primary,
                              foregroundColor: theme.colorScheme.onPrimary,
                              elevation: 0,
                              padding: const EdgeInsets.symmetric(vertical: 16),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(8),
                              ),
                            ),
                            child: Text(
                              'Je suis client',
                              style: GoogleFonts.poppins(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      // cta_seconda: 362x54, outlined #EDAE10
                      Padding(
                        padding:
                            EdgeInsets.symmetric(horizontal: horizontalPadding),
                        child: SizedBox(
                          width: double.infinity,
                          height: 54,
                          child: OutlinedButton(
                            onPressed: () => context.push('/driver-login'),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: theme.colorScheme.primary,
                              side: BorderSide(
                                  color: theme.colorScheme.primary, width: 2),
                              padding: const EdgeInsets.symmetric(vertical: 16),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(8),
                              ),
                            ),
                            child: Text(
                              'Je suis chauffeur',
                              style: GoogleFonts.poppins(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 24),
                      Padding(
                        padding:
                            EdgeInsets.symmetric(horizontal: horizontalPadding),
                        child: Wrap(
                          alignment: WrapAlignment.center,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              'En continuant, vous acceptez nos ',
                              style: GoogleFonts.poppins(
                                fontSize: 12,
                                color: subtitleColor,
                              ),
                            ),
                            GestureDetector(
                              onTap: () => context.push('/terms'),
                              child: Text(
                                'CGU',
                                style: GoogleFonts.poppins(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: _ctaColor,
                                  decoration: TextDecoration.underline,
                                ),
                              ),
                            ),
                            Text(
                              ' et notre ',
                              style: GoogleFonts.poppins(
                                fontSize: 12,
                                color: subtitleColor,
                              ),
                            ),
                            GestureDetector(
                              onTap: () => context.push('/privacy-policy'),
                              child: Text(
                                'politique de confidentialité',
                                style: GoogleFonts.poppins(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: _ctaColor,
                                  decoration: TextDecoration.underline,
                                ),
                              ),
                            ),
                            Text(
                              '.',
                              style: GoogleFonts.poppins(
                                fontSize: 12,
                                color: subtitleColor,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
