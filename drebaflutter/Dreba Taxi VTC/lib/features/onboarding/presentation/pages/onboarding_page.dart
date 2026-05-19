import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../../core/services/notification_service.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/responsive_helper.dart';

/// Clé pour marquer l'onboarding comme vu (nouveaux utilisateurs uniquement).
const String _kOnboardingCompleted = 'onboarding_completed';

/// Chemins des assets onboarding (design blanc, illustrations DREBA).
const String _kImagePage1 = 'assets/icons/onboarding_sans bouton1.png';
const String _kImagePage2 = 'assets/icons/onboarding_sans bouton2.png';
const String _kButtonAsset = 'assets/icons/onboarding_bouton1.png';

/// Page d'onboarding en 3 écrans — fond blanc, illustrations, catégories taxi, bouton PNG.
class OnboardingPage extends StatefulWidget {
  const OnboardingPage({super.key});

  @override
  State<OnboardingPage> createState() => _OnboardingPageState();
}

class _OnboardingPageState extends State<OnboardingPage> {
  final PageController _pageController = PageController();
  int _currentPage = 0;
  bool _isCheckingConnectivity = false;
  bool _isValidatingFinalStep = false;
  bool? _hasConnectivity;
  bool _permissionsRequested = false;

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _completeOnboarding() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kOnboardingCompleted, true);
    if (!mounted) return;
    context.go('/welcome-choice');
  }

  void _onNext() {
    if (_currentPage < 2) {
      _pageController.nextPage(
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
      );
    } else {
      _validateFinalStepAndComplete();
    }
  }

  Future<bool> _checkConnectivity() async {
    if (mounted) {
      setState(() => _isCheckingConnectivity = true);
    }
    try {
      // 1) Vérifier d'abord si le périphérique a un réseau (wifi/mobile)
      final list = await Connectivity().checkConnectivity();
      final hasNetwork = list.isNotEmpty &&
          list.any((r) =>
              r != ConnectivityResult.none &&
              r != ConnectivityResult.bluetooth);
      // 2) Tester un accès HTTP (certains réseaux bloquent Google)
      bool httpOk = false;
      final urls = [
        'https://clients3.google.com/generate_204',
        'https://www.google.com/generate_204',
      ];
      for (final url in urls) {
        try {
          final response = await http
              .get(Uri.parse(url))
              .timeout(const Duration(seconds: 4));
          if (response.statusCode == 204 ||
              (response.statusCode >= 200 && response.statusCode < 400)) {
            httpOk = true;
            break;
          }
        } catch (_) {}
      }
      // Considérer connecté si HTTP OK, ou si le périphérique a du réseau (évite blocage en debug/firewall)
      final connected = httpOk || hasNetwork;
      if (mounted) {
        setState(() => _hasConnectivity = connected);
      }
      return connected;
    } catch (_) {
      if (mounted) {
        setState(() => _hasConnectivity = false);
      }
      return false;
    } finally {
      if (mounted) {
        setState(() => _isCheckingConnectivity = false);
      }
    }
  }

  Future<void> _requestOnboardingPermissions() async {
    if (kIsWeb || _permissionsRequested) return;
    _permissionsRequested = true;
    final denied = <String>[];
    final isAndroid =
        mounted && Theme.of(context).platform == TargetPlatform.android;

    // S'assurer que le service notifications est prêt avant la demande
    await NotificationService.initialize(requestPermission: false);

    final locationStatus = await Permission.locationWhenInUse.request();
    if (!locationStatus.isGranted) {
      denied.add('localisation');
    }

    // Petit délai pour éviter que la 2ᵉ boîte de dialogue soit bloquée (Android)
    await Future<void>.delayed(const Duration(milliseconds: 400));

    // Sur Android 13+, permission_handler déclenche la boîte POST_NOTIFICATIONS.
    // Sur iOS, Firebase Messaging gère la demande.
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
            'Autorisations ${denied.join(' et ')} refusées. Vous pourrez les activer plus tard dans les paramètres.',
          ),
          backgroundColor: AppTheme.errorRed,
        ),
      );
    }
  }

  Future<void> _validateFinalStepAndComplete() async {
    if (_isValidatingFinalStep || _isCheckingConnectivity) return;
    if (mounted) {
      setState(() => _isValidatingFinalStep = true);
    }

    final connected = await _checkConnectivity();
    if (!connected && mounted) {
      final continueAnyway = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => AlertDialog(
          title: Text(
            'Connexion non détectée',
            style: GoogleFonts.poppins(fontWeight: FontWeight.w700),
          ),
          content: Text(
            'Nous n\'avons pas pu vérifier votre connexion Internet. '
            'Vous pouvez réessayer ou continuer quand même (l\'app fonctionnera lorsque le réseau sera disponible).',
            style: GoogleFonts.poppins(fontSize: 15),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Réessayer'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              style: FilledButton.styleFrom(
                backgroundColor: AppTheme.primaryGreen,
                foregroundColor: Colors.white,
              ),
              child: const Text('Continuer quand même'),
            ),
          ],
        ),
      );
      if (!mounted) return;
      setState(() => _isValidatingFinalStep = false);
      if (continueAnyway == true) {
        await _requestOnboardingPermissions();
        if (!mounted) return;
        setState(() => _isValidatingFinalStep = false);
        await _completeOnboarding();
      }
      return;
    }

    await _requestOnboardingPermissions();
    if (!mounted) return;
    setState(() => _isValidatingFinalStep = false);
    await _completeOnboarding();
  }

  Future<void> _retryConnectivity() async {
    final connected = await _checkConnectivity();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          connected
              ? 'Connexion rétablie. Vous pouvez continuer.'
              : 'Toujours hors ligne. Réessayez dans un instant.',
        ),
        backgroundColor: connected ? AppTheme.primaryGreen : AppTheme.errorRed,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    const double designWidth = 393;
    final scaleW = size.width / designWidth;
    final hp = ResponsiveHelper.horizontalPadding(context);
    final vp = ResponsiveHelper.verticalPadding(context);

    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Stack(
          children: [
            PageView(
              controller: _pageController,
              onPageChanged: (i) {
                setState(() => _currentPage = i);
                if (i == 2 && _hasConnectivity == null && !_isCheckingConnectivity) {
                  _checkConnectivity();
                }
              },
              children: [
                _OnboardingSlide(
                  imagePath: _kImagePage1,
                  title: 'DREBA TAXI',
                  tagline: 'Trouve un chauffeur en quelques secondes.',
                ),
                _OnboardingSlide(
                  imagePath: _kImagePage2,
                  title: 'DREBA TAXI',
                  tagline:
                      'Des véhicules autour de toi, une prise en charge rapide, un prix clair.',
                ),
                _OnboardingCategoriesSlide(),
              ],
            ),
            // Ignorer (Skip) — coin supérieur droit
            Positioned(
              top: vp * 2,
              right: hp * 1.5,
              child: TextButton(
                onPressed: _currentPage == 2
                    ? _validateFinalStepAndComplete
                    : _completeOnboarding,
                child: Text(
                  'Ignorer',
                  style: GoogleFonts.inter(
                    fontSize: ResponsiveHelper.bodyFontSize(context) + 2,
                    fontWeight: FontWeight.w500,
                    color: AppTheme.grey700,
                  ),
                ),
              ),
            ),
            if (_currentPage == 2)
              Positioned(
                left: hp * 1.5,
                right: hp * 1.5,
                bottom: 192,
                child: _buildConnectivityCard(),
              ),
            // Bouton PNG cliquable — bas centre
            Positioned(
              left: (size.width - 86 * scaleW) / 2,
              bottom: 80,
              child: GestureDetector(
                onTap: (_isValidatingFinalStep || _isCheckingConnectivity)
                    ? null
                    : _onNext,
                behavior: HitTestBehavior.opaque,
                child: SizedBox(
                  width: 86 * scaleW,
                  height: 86 * scaleW,
                  child: Image.asset(
                    _kButtonAsset,
                    fit: BoxFit.contain,
                    errorBuilder: (_, __, ___) => _buildFallbackButton(),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildConnectivityCard() {
    final isOffline = _hasConnectivity == false;
    final isOnline = _hasConnectivity == true;
    final cardColor = isOffline
        ? const Color(0xFFFFF1F0)
        : isOnline
            ? const Color(0xFFF2FBF4)
            : AppTheme.grey100;
    final borderColor = isOffline
        ? AppTheme.errorRed.withOpacity(0.3)
        : isOnline
            ? AppTheme.primaryGreen.withOpacity(0.3)
            : AppTheme.grey300;
    final iconColor = isOffline
        ? AppTheme.errorRed
        : isOnline
            ? AppTheme.primaryGreen
            : AppTheme.grey600;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (_isCheckingConnectivity)
                SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: iconColor,
                  ),
                )
              else
                Icon(
                  isOffline ? Icons.wifi_off_rounded : Icons.wifi_rounded,
                  size: 18,
                  color: iconColor,
                ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _isCheckingConnectivity
                      ? 'Vérification de la connexion...'
                      : isOffline
                          ? 'Connexion Internet indisponible'
                          : isOnline
                              ? 'Connexion détectée'
                              : 'Vérification réseau',
                  style: GoogleFonts.inter(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                ),
              ),
              if (isOffline)
                TextButton(
                  onPressed:
                      _isCheckingConnectivity ? null : _retryConnectivity,
                  style: TextButton.styleFrom(
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                  ),
                  child: Text(
                    'Réessayer',
                    style: GoogleFonts.inter(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.errorRed,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'En continuant, l\'app demandera les autorisations localisation et notifications.',
            style: GoogleFonts.inter(
              fontSize: 12,
              color: AppTheme.grey600,
              height: 1.25,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFallbackButton() {
    return Container(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: AppTheme.accentYellow,
        boxShadow: [
          BoxShadow(
            color: AppTheme.accentYellow.withOpacity(0.5),
            blurRadius: 12,
            spreadRadius: 2,
          ),
        ],
      ),
      child: Icon(
        Icons.arrow_forward_rounded,
        color: Theme.of(context).colorScheme.onSurface,
        size: 36,
      ),
    );
  }
}

/// Slide expliquant les catégories Simple, Standard, VIP.
class _OnboardingCategoriesSlide extends StatelessWidget {
  const _OnboardingCategoriesSlide();

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    const double designWidth = 393;
    final scaleW = size.width / designWidth;
    final titleSize = (22 * scaleW).clamp(18.0, 26.0);
    final bodySize = (14 * scaleW).clamp(12.0, 16.0);

    return SingleChildScrollView(
      padding: EdgeInsets.symmetric(
        horizontal: 28 * scaleW,
        vertical: 48,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 48),
          Text(
            'Choisissez votre taxi',
            style: GoogleFonts.inter(
              fontSize: titleSize,
              fontWeight: FontWeight.w700,
              color: Theme.of(context).colorScheme.onSurface,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          Text(
            'Trois catégories pour s\'adapter à vos besoins',
            style: GoogleFonts.inter(
              fontSize: bodySize,
              fontWeight: FontWeight.w400,
              color: AppTheme.grey600,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 32),
          _CategoryRow(
            imagePath: 'assets/icons/SIMPLE.png',
            title: 'Simple',
            desc: 'Prix attractif, idéal pour vos trajets quotidiens.',
            color: AppTheme.grey700,
          ),
          const SizedBox(height: 16),
          _CategoryRow(
            imagePath: 'assets/icons/STANDARD.png',
            title: 'Standard',
            desc: 'Confort et qualité au meilleur rapport prix.',
            color: AppTheme.primaryOrange,
          ),
          const SizedBox(height: 16),
          _CategoryRow(
            imagePath: 'assets/icons/VIP.png',
            title: 'VIP',
            desc: 'Véhicules premium et chauffeurs expérimentés.',
            color: AppTheme.accentGold,
          ),
          const SizedBox(height: 24),
          Text(
            'Le prix s\'affiche avant validation.',
            style: GoogleFonts.inter(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: AppTheme.grey500,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

class _CategoryRow extends StatelessWidget {
  final String imagePath;
  final String title;
  final String desc;
  final Color color;

  const _CategoryRow({
    required this.imagePath,
    required this.title,
    required this.desc,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: color.withOpacity(0.08),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withOpacity(0.3)),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 48,
            height: 48,
            child: Image.asset(
              imagePath,
              fit: BoxFit.contain,
              errorBuilder: (_, __, ___) => Icon(
                Icons.directions_car,
                color: color,
                size: 36,
              ),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: GoogleFonts.inter(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  desc,
                  style: GoogleFonts.inter(
                    fontSize: 13,
                    color: AppTheme.grey600,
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

/// Slide onboarding : texte centré en haut, illustration en bas. Responsive.
class _OnboardingSlide extends StatelessWidget {
  final String imagePath;
  final String title;
  final String tagline;

  const _OnboardingSlide({
    required this.imagePath,
    required this.title,
    required this.tagline,
  });

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    const double designWidth = 393;
    const double designHeight = 852;
    final scaleW = size.width / designWidth;
    final scaleH = size.height / designHeight;
    // Responsive : tailles adaptées à l'écran
    final titleSize = (24 * scaleW).clamp(20.0, 28.0);
    final taglineSize = (16 * scaleW).clamp(14.0, 18.0);

    return LayoutBuilder(
      builder: (context, _) {
        return SizedBox(
          width: size.width,
          height: size.height,
          child: Column(
            mainAxisSize: MainAxisSize.max,
            children: [
              // Espace haut
              SizedBox(height: 32 * scaleH),
              // Texte — centré en haut (remonté vers le centre de l'écran)
              Padding(
                padding: EdgeInsets.symmetric(horizontal: 28 * scaleW),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Text(
                      title,
                      style: GoogleFonts.inter(
                        fontSize: titleSize,
                        fontWeight: FontWeight.w700,
                        color: Theme.of(context).colorScheme.onSurface,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    SizedBox(height: 10 * scaleH),
                    Text(
                      tagline,
                      style: GoogleFonts.inter(
                        fontSize: taglineSize,
                        fontWeight: FontWeight.w400,
                        color: AppTheme.grey600,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
              SizedBox(height: 24 * scaleH),
              // Illustration — occupe le reste
              Expanded(
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: 20 * scaleW),
                  child: Image.asset(
                    imagePath,
                    fit: BoxFit.contain,
                    errorBuilder: (_, __, ___) => _buildPlaceholder(size),
                  ),
                ),
              ),
              SizedBox(height: 100 * scaleH),
            ],
          ),
        );
      },
    );
  }

  Widget _buildPlaceholder(Size size) {
    return Container(
      width: double.infinity,
      height: double.infinity,
      color: AppTheme.grey100,
      child: const Icon(
        Icons.image_not_supported,
        size: 48,
        color: AppTheme.grey500,
      ),
    );
  }
}

/// Vérifie si l'onboarding a déjà été vu.
Future<bool> hasCompletedOnboarding() async {
  final prefs = await SharedPreferences.getInstance();
  return prefs.getBool(_kOnboardingCompleted) ?? false;
}
