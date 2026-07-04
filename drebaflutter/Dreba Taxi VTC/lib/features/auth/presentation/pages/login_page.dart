import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter_animate/flutter_animate.dart';
import '../../../../core/utils/app_navigation_helper.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/responsive_helper.dart';

class LoginPage extends StatelessWidget {
  const LoginPage({super.key});

  @override
  Widget build(BuildContext context) {
    final isCompact = MediaQuery.of(context).size.height < 680;

    return Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: [
          _buildBackground(context),
          SafeArea(
            child: Column(
              children: [
                _buildHeader(context),
                Expanded(
                  child: SingleChildScrollView(
                    padding: EdgeInsets.symmetric(
                      horizontal: ResponsiveHelper.horizontalPadding(context),
                      vertical: isCompact ? 16 : 24,
                    ),
                    child: Column(
                      children: [
                        SizedBox(height: isCompact ? 20 : 32),
                        _buildHeroSection(context, isCompact),
                        SizedBox(height: isCompact ? 28 : 40),
                        _buildTitleSection(context, isCompact),
                        SizedBox(height: isCompact ? 24 : 32),
                        _buildChoiceCard(
                          context,
                          isCompact: isCompact,
                          icon: Icons.person_rounded,
                          label: 'Client',
                          description: 'Réservez un taxi en quelques tap',
                          accentColor: AppTheme.primaryOrange,
                          onTap: () => context.push('/client-login'),
                          delay: 200,
                        ),
                        SizedBox(
                            height: ResponsiveHelper.verticalPadding(context) *
                                1.2),
                        _buildChoiceCard(
                          context,
                          isCompact: isCompact,
                          icon: Icons.local_taxi_rounded,
                          label: 'Chauffeur',
                          description: 'Gérez vos courses et revenus',
                          accentColor: AppTheme.accentYellow,
                          onTap: () => context.push('/driver-login'),
                          delay: 350,
                        ),
                        SizedBox(height: isCompact ? 24 : 32),
                      ],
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

  Widget _buildBackground(BuildContext context) {
    final size = MediaQuery.of(context).size;
    return Stack(
      fit: StackFit.expand,
      children: [
        // Base gradient
        Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Color(0xFF05070A),
                Color(0xFF0A0E14),
                Color(0xFF080C12),
                Color(0xFF05070A),
              ],
              stops: [0.0, 0.35, 0.65, 1.0],
            ),
          ),
        ),
        // Subtle grid overlay
        CustomPaint(
          painter: _GridPainter(),
          size: size,
        ),
        // Glow orbs
        Positioned(
          top: size.height * 0.08,
          left: size.width * -0.1,
          child: Container(
            width: size.width * 0.6,
            height: size.width * 0.6,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(
                colors: [
                  AppTheme.primaryOrange.withOpacity(0.12),
                  AppTheme.primaryOrange.withOpacity(0.04),
                  Colors.transparent,
                ],
                stops: const [0.0, 0.5, 1.0],
              ),
            ),
          ),
        ),
        Positioned(
          bottom: size.height * 0.15,
          right: size.width * -0.15,
          child: Container(
            width: size.width * 0.5,
            height: size.width * 0.5,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(
                colors: [
                  AppTheme.accentYellow.withOpacity(0.08),
                  AppTheme.accentYellow.withOpacity(0.02),
                  Colors.transparent,
                ],
                stops: const [0.0, 0.6, 1.0],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildHeader(BuildContext context) {
    final horizontalPadding = ResponsiveHelper.horizontalPadding(context);
    final titleSize = ResponsiveHelper.titleFontSize(context);
    final iconSize = ResponsiveHelper.iconSize(context);
    final isVerySmall = ResponsiveHelper.isVerySmallScreen(context);

    return Padding(
      padding: EdgeInsets.fromLTRB(
        horizontalPadding,
        isVerySmall ? 12 : 16,
        horizontalPadding,
        isVerySmall ? 6 : 8,
      ),
      child: Row(
        children: [
          IconButton(
            icon: Icon(
              Icons.arrow_back_rounded,
              color: Colors.white.withOpacity(0.85),
              size: iconSize,
            ),
            onPressed: () => AppNavigationHelper.exitToWelcomeChoice(context),
            padding: isVerySmall ? const EdgeInsets.all(8) : null,
            constraints: isVerySmall
                ? const BoxConstraints(minWidth: 36, minHeight: 36)
                : null,
          ),
          const Spacer(),
          Text(
            'Taxi DREBA',
            style: GoogleFonts.poppins(
              fontSize: titleSize * 0.95,
              fontWeight: FontWeight.w600,
              color: Colors.white,
              letterSpacing: 0.5,
            ),
          ),
          const Spacer(),
          SizedBox(width: iconSize + (isVerySmall ? 8 : 16)),
        ],
      ),
    );
  }

  Widget _buildHeroSection(BuildContext context, bool isCompact) {
    final size = isCompact ? 88.0 : 108.0;
    final iconSize = isCompact ? 40.0 : 50.0;

    return Stack(
      alignment: Alignment.center,
      children: [
        // Outer glow ring
        Container(
          width: size + 48,
          height: size + 48,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(
              color: AppTheme.primaryOrange.withOpacity(0.15),
              width: 1,
            ),
            boxShadow: [
              BoxShadow(
                color: AppTheme.primaryOrange.withOpacity(0.2),
                blurRadius: 32,
                spreadRadius: 0,
              ),
            ],
          ),
        ),
        // Inner ring
        Container(
          width: size + 24,
          height: size + 24,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(
              color: AppTheme.primaryOrange.withOpacity(0.35),
              width: 1.5,
            ),
          ),
        ),
        // Core circle with gradient
        Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                AppTheme.accentYellow,
                AppTheme.primaryOrange,
                AppTheme.primaryGreenDark,
              ],
              stops: [0.0, 0.5, 1.0],
            ),
            boxShadow: [
              BoxShadow(
                color: AppTheme.primaryOrange.withOpacity(0.5),
                blurRadius: 24,
                spreadRadius: 0,
              ),
              BoxShadow(
                color: Colors.black.withOpacity(0.3),
                blurRadius: 16,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Icon(
            Icons.account_circle_rounded,
            size: iconSize,
            color: Colors.white,
          ),
        ),
      ],
    ).animate().fadeIn(duration: 500.ms).scale(
        begin: const Offset(0.85, 0.85),
        end: const Offset(1, 1),
        duration: 550.ms,
        curve: Curves.easeOutCubic);
  }

  Widget _buildTitleSection(BuildContext context, bool isCompact) {
    return Column(
      children: [
        Text(
          'Sélectionnez votre interface',
          style: GoogleFonts.poppins(
            fontSize: ResponsiveHelper.titleFontSize(context) * 1.05,
            fontWeight: FontWeight.w600,
            color: Colors.white,
            letterSpacing: 0.3,
          ),
          textAlign: TextAlign.center,
        ),
        SizedBox(height: isCompact ? 10 : 14),
        Text(
          'Connectez-vous pour accéder à votre tableau de bord',
          style: GoogleFonts.poppins(
            fontSize: ResponsiveHelper.bodyFontSize(context) * 0.9,
            fontWeight: FontWeight.w400,
            color: Colors.white.withOpacity(0.5),
            height: 1.45,
            letterSpacing: 0.2,
          ),
          textAlign: TextAlign.center,
        ),
      ],
    ).animate().fadeIn(duration: 400.ms, delay: 100.ms).slideY(
        begin: 0.06,
        end: 0,
        duration: 400.ms,
        delay: 100.ms,
        curve: Curves.easeOutCubic);
  }

  Widget _buildChoiceCard(
    BuildContext context, {
    required bool isCompact,
    required IconData icon,
    required String label,
    required String description,
    required Color accentColor,
    required VoidCallback onTap,
    required int delay,
  }) {
    final borderRadius = ResponsiveHelper.borderRadius(context) * 1.5;
    final horizontalPadding = ResponsiveHelper.horizontalPadding(context);
    final bodySize = ResponsiveHelper.bodyFontSize(context);
    final iconSize =
        ResponsiveHelper.iconSize(context, small: 30, medium: 36, large: 42);

    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(borderRadius),
            splashColor: accentColor.withOpacity(0.2),
            highlightColor: accentColor.withOpacity(0.08),
            child: Container(
              width: double.infinity,
              padding: EdgeInsets.symmetric(
                horizontal: horizontalPadding * 1.5,
                vertical: isCompact ? 20 : 24,
              ),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(borderRadius),
                color: Colors.white.withOpacity(0.06),
                border: Border.all(
                  color: accentColor.withOpacity(0.35),
                  width: 1,
                ),
                boxShadow: [
                  BoxShadow(
                    color: accentColor.withOpacity(0.15),
                    blurRadius: 20,
                    spreadRadius: -2,
                    offset: const Offset(0, 4),
                  ),
                  BoxShadow(
                    color: Colors.black.withOpacity(0.25),
                    blurRadius: 16,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: Row(
                children: [
                  Container(
                    width: iconSize + 24,
                    height: iconSize + 24,
                    decoration: BoxDecoration(
                      color: accentColor.withOpacity(0.2),
                      borderRadius: BorderRadius.circular(borderRadius * 0.5),
                      border: Border.all(
                        color: accentColor.withOpacity(0.4),
                        width: 1,
                      ),
                    ),
                    child: Icon(
                      icon,
                      color: accentColor,
                      size: iconSize,
                    ),
                  ),
                  SizedBox(width: horizontalPadding * 1.3),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Connexion $label',
                          style: GoogleFonts.poppins(
                            fontSize: bodySize * 1.12,
                            fontWeight: FontWeight.w600,
                            color: Colors.white,
                            letterSpacing: 0.2,
                          ),
                        ),
                        SizedBox(height: 4),
                        Text(
                          description,
                          style: GoogleFonts.poppins(
                            fontSize: bodySize * 0.85,
                            fontWeight: FontWeight.w400,
                            color: Colors.white.withOpacity(0.6),
                            letterSpacing: 0.15,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: accentColor.withOpacity(0.2),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: accentColor.withOpacity(0.5),
                        width: 1,
                      ),
                    ),
                    child: Icon(
                      Icons.arrow_forward_rounded,
                      size: 18,
                      color: accentColor,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ).animate().fadeIn(duration: 450.ms, delay: delay.ms).slideX(
        begin: 0.04,
        end: 0,
        duration: 450.ms,
        delay: delay.ms,
        curve: Curves.easeOutCubic);
  }
}

/// Painter pour une grille de points subtile (style futuriste)
class _GridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    const spacing = 28.0;
    final paint = Paint()
      ..color = Colors.white.withOpacity(0.03)
      ..strokeWidth = 1;

    for (double x = 0; x < size.width + spacing; x += spacing) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
    for (double y = 0; y < size.height + spacing; y += spacing) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }

    // Dots at intersections for a more tech look
    final dotPaint = Paint()
      ..color = AppTheme.primaryOrange.withOpacity(0.04)
      ..style = PaintingStyle.fill;

    for (double x = spacing; x < size.width; x += spacing) {
      for (double y = spacing; y < size.height; y += spacing) {
        canvas.drawCircle(Offset(x, y), 1, dotPaint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
