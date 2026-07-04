import 'dart:async';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter_animate/flutter_animate.dart';
import '../../../../core/services/firestore_service.dart';
import '../../../../core/services/session_service.dart';
import '../../../../core/services/app_analytics_service.dart';
import '../../../../core/utils/app_navigation_helper.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/responsive_helper.dart';

/// Écran de transition après connexion : salutation courte puis redirection.
/// Design 2026 : épuré, fluide, pas de délai artificiel long.
class HelloPage extends StatefulWidget {
  final String accountType; // 'client' ou 'driver'

  const HelloPage({
    super.key,
    required this.accountType,
  });

  @override
  State<HelloPage> createState() => _HelloPageState();
}

class _HelloPageState extends State<HelloPage> {
  String? _userName;
  bool _isPreloading = true;
  double _preloadProgress = 0.0;
  final _firestore = FirestoreService();

  @override
  void initState() {
    super.initState();
    _loadUserData();
    _preloadAccountData();
  }

  Future<void> _loadUserData() async {
    try {
      String? name;
      switch (widget.accountType) {
        case 'client':
          name = await SessionService.getClientName();
          break;
        case 'driver':
          name = await SessionService.getDriverName();
          break;
        default:
          name = null;
          break;
      }

      if (mounted) {
        setState(() {
          _userName = name ?? 'Utilisateur';
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _userName = 'Utilisateur';
        });
      }
    }
  }

  Future<void> _preloadAccountData() async {
    final stopwatch = Stopwatch()..start();

    try {
      switch (widget.accountType) {
        case 'client':
          await _preloadClientData();
          break;
        case 'driver':
          await _preloadDriverData();
          break;
        default:
          await Future.delayed(const Duration(milliseconds: 300));
          break;
      }
    } catch (e) {
      debugPrint('Erreur préchargement: $e');
    }

    if (mounted) setState(() => _preloadProgress = 1.0);

    // Délai minimum court pour éviter flash (600 ms max, pas 1.5 s)
    const minDuration = 600;
    final elapsed = stopwatch.elapsedMilliseconds;
    if (elapsed < minDuration) {
      await Future.delayed(Duration(milliseconds: minDuration - elapsed));
    }

    if (!mounted) return;
    setState(() => _isPreloading = false);

    await Future.delayed(const Duration(milliseconds: 350));

    if (!mounted) return;
    switch (widget.accountType) {
      case 'client':
        AppAnalyticsService.logLogin(method: 'phone');
        AppAnalyticsService.setUserRole('client');
        context.go('/client-dashboard');
        break;
      case 'driver':
        AppAnalyticsService.logLogin(method: 'phone');
        AppAnalyticsService.setUserRole('driver');
        context.go('/driver-dashboard');
        break;
      default:
        AppNavigationHelper.logout(context);
        break;
    }
  }

  Future<void> _preloadClientData() async {
    try {
      final phone = await SessionService.getClientPhoneE164();
      if (phone == null) return;

      final bookingsStream = _firestore.watchClientBookingsByPhone(phone);
      await bookingsStream.first.timeout(
        const Duration(seconds: 2),
        onTimeout: () => [],
      );
    } catch (e) {
      if (mounted) setState(() => _preloadProgress = 1.0);
    }
  }

  Future<void> _preloadDriverData() async {
    try {
      final driverId = await SessionService.getDriverId();
      if (driverId == null) return;

      await _firestore.getDriver(driverId);

      final bookingsStream = _firestore.watchDriverBookings(driverId);
      await bookingsStream.first.timeout(
        const Duration(seconds: 2),
        onTimeout: () => [],
      );
    } catch (e) {
      if (mounted) setState(() => _preloadProgress = 1.0);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final surface = isDark ? const Color(0xFF0D0D0D) : const Color(0xFFFAFAFA);
    final onSurface = isDark ? Colors.white : const Color(0xFF1A1A1A);
    final onSurfaceVariant = isDark ? Colors.white70 : const Color(0xFF666666);
    final accent = isDark ? AppTheme.darkAccentYellow : AppTheme.accentGold;

    return Scaffold(
      backgroundColor: surface,
      body: SafeArea(
        child: Center(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final titleSize = ResponsiveHelper.titleFontSize(context);
              final subtitleSize = ResponsiveHelper.subtitleFontSize(context);
              final vp = ResponsiveHelper.verticalPadding(context);

              return Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  // Avatar / icône minimal 2026
                  Container(
                    width: 72,
                    height: 72,
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: 0.15),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      _getAccountIcon(),
                      color: accent,
                      size: 36,
                    ),
                  )
                      .animate()
                      .fadeIn(duration: 280.ms)
                      .scale(begin: const Offset(0.92, 0.92), end: const Offset(1, 1), curve: Curves.easeOut),

                  SizedBox(height: vp * 1.8),

                  // Titre : prénom seulement, sobre
                  Text(
                    _userName ?? 'Utilisateur',
                    style: GoogleFonts.poppins(
                      fontSize: titleSize * 1.35,
                      fontWeight: FontWeight.w600,
                      color: onSurface,
                      letterSpacing: -0.5,
                    ),
                    textAlign: TextAlign.center,
                  )
                      .animate()
                      .fadeIn(duration: 320.ms, delay: 80.ms)
                      .slideY(begin: 0.06, end: 0, duration: 320.ms, curve: Curves.easeOut),

                  SizedBox(height: vp * 0.5),

                  Text(
                    _getWelcomeMessage(),
                    style: GoogleFonts.poppins(
                      fontSize: subtitleSize * 0.85,
                      fontWeight: FontWeight.w400,
                      color: onSurfaceVariant,
                      letterSpacing: 0.2,
                    ),
                    textAlign: TextAlign.center,
                  )
                      .animate()
                      .fadeIn(duration: 320.ms, delay: 160.ms),

                  SizedBox(height: vp * 2),

                  if (_isPreloading)
                    SizedBox(
                      width: 160,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: _preloadProgress,
                          backgroundColor: onSurface.withValues(alpha: 0.08),
                          valueColor: AlwaysStoppedAnimation<Color>(accent),
                          minHeight: 4,
                        ),
                      ),
                    ).animate().fadeIn(duration: 240.ms, delay: 200.ms)
                  else
                    Icon(
                      Icons.check_rounded,
                      color: accent,
                      size: 28,
                    ).animate().fadeIn(duration: 220.ms).scale(begin: const Offset(0.8, 0.8), end: const Offset(1, 1)),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  IconData _getAccountIcon() {
    switch (widget.accountType) {
      case 'client':
        return Icons.person_rounded;
      case 'driver':
        return Icons.directions_car_rounded;
      default:
        return Icons.person_rounded;
    }
  }

  String _getWelcomeMessage() {
    switch (widget.accountType) {
      case 'client':
        return 'Préparation de votre espace...';
      case 'driver':
        return 'Chargement de votre espace...';
      default:
        return 'Chargement...';
    }
  }
}
