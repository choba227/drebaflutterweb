import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../onboarding/presentation/pages/onboarding_page.dart';

/// Page d'accueil DREBA - Design épuré avec fond #FEC400 et logo centré.
/// Animation fluide type "eau" : mouvement doux et ondulant.
/// Après 3 secondes : invite l'utilisateur à toucher l'écran pour continuer.
class WelcomePage extends StatefulWidget {
  const WelcomePage({super.key});

  @override
  State<WelcomePage> createState() => _WelcomePageState();
}

class _WelcomePageState extends State<WelcomePage>
    with TickerProviderStateMixin {
  static const String _logoPath = 'assets/icons/Logo_dreba.png';
  static const Color _bgColor = Color(0xFFFEC400);

  late AnimationController _waveController;
  bool _showTouchHint = false;
  bool _isNavigating = false;
  Timer? _hintTimer;
  Timer? _webAutoContinueTimer;

  @override
  void initState() {
    super.initState();
    _waveController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3000),
    )..repeat();
    _hintTimer = Timer(const Duration(seconds: 3), () {
      if (!mounted) return;
      setState(() => _showTouchHint = true);
      if (kIsWeb) {
        _webAutoContinueTimer = Timer(const Duration(seconds: 5), () {
          if (mounted && !_isNavigating) _goToNext(context);
        });
      }
    });
  }

  @override
  void dispose() {
    _hintTimer?.cancel();
    _webAutoContinueTimer?.cancel();
    _waveController.dispose();
    super.dispose();
  }

  Future<void> _goToNext(BuildContext context) async {
    if (_isNavigating) return;
    _isNavigating = true;
    _webAutoContinueTimer?.cancel();
    try {
      final completed = await hasCompletedOnboarding();
      if (!context.mounted) return;
      if (completed) {
        context.go('/welcome-choice');
      } else {
        context.go('/onboarding');
      }
    } finally {
      _isNavigating = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bgColor,
      body: Stack(
        fit: StackFit.expand,
        children: [
          _buildBackground(),
          _buildLogo(context),
          if (_showTouchHint)
            Positioned(
              left: 24,
              right: 24,
              bottom: kIsWeb ? 120 : 80,
              child: AnimatedOpacity(
                opacity: _showTouchHint ? 1.0 : 0.0,
                duration: const Duration(milliseconds: 500),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      kIsWeb
                          ? 'Cliquez pour continuer'
                          : 'Touchez l\'écran pour continuer',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.poppins(
                        fontSize: 20,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                      ),
                    ),
                    if (kIsWeb) ...[
                      const SizedBox(height: 16),
                      FilledButton(
                        onPressed:
                            _isNavigating ? null : () => _goToNext(context),
                        style: FilledButton.styleFrom(
                          backgroundColor: Colors.white,
                          foregroundColor: _bgColor,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 32,
                            vertical: 14,
                          ),
                        ),
                        child: Text(
                          'Continuer',
                          style: GoogleFonts.poppins(
                            fontWeight: FontWeight.w700,
                            fontSize: 16,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => _goToNext(context),
              child: const SizedBox.expand(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBackground() {
    return Container(
      decoration: const BoxDecoration(
        color: _bgColor,
      ),
    );
  }

  /// Animation fluide comme l'eau : ondulation douce et continue.
  Widget _buildLogo(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    // Dimensions du logo : 280.86 x 202 (spec Android/iOS)
    // Adaptation responsive : on scale si écran petit
    const designWidth = 393.0;
    const designHeight = 852.0;
    const logoWidth = 280.86;
    const logoHeight = 202.0;
    const centerYOffset =
        -71.0; // iOS spec : logo légèrement au-dessus du centre

    final scaleW = size.width / designWidth;
    final scaleH = size.height / designHeight;
    final scale = math.min(scaleW, scaleH);

    final w = logoWidth * scale;
    final h = logoHeight * scale;

    return Center(
      child: Transform.translate(
        offset: Offset(0, centerYOffset * (size.height / designHeight)),
        child: AnimatedBuilder(
          animation: _waveController,
          builder: (context, child) {
            // Ondulation fluide type eau : sin + cos pour mouvement organique
            final t = _waveController.value * 2 * math.pi;
            final floatY = math.sin(t) * 4;
            final scaleWave = 1.0 + math.sin(t * 0.7) * 0.02;
            return Transform.translate(
              offset: Offset(0, floatY),
              child: Transform.scale(
                scale: scaleWave,
                child: child,
                ),
              );
            },
          child: Image.asset(
            _logoPath,
            width: w,
            height: h,
            fit: BoxFit.contain,
            errorBuilder: (_, __, ___) => _buildFallbackLogo(w, h),
          ),
        ),
      ),
    );
  }

  Widget _buildFallbackLogo(double w, double h) {
    return SizedBox(
      width: w,
      height: h,
      child: Center(
        child: Text(
          'DREBA',
          style: TextStyle(
            fontSize: 32,
            fontWeight: FontWeight.w800,
            letterSpacing: 4,
                  color: Colors.white,
          ),
        ),
      ),
    );
  }
}
