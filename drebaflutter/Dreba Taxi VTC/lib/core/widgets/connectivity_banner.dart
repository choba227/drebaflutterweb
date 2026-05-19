import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../theme/app_theme.dart';

/// Bannière affichée en haut de l'écran lorsque la connexion réseau est perdue.
/// Affiche « Pas de connexion » et un bouton « Réessayer » pour relancer une vérification.
/// À placer en premier dans une Column (ou en overlay) sur les écrans principaux.
class ConnectivityBanner extends StatefulWidget {
  const ConnectivityBanner({super.key, this.onRetry});

  /// Appelé quand l'utilisateur tape « Réessayer » (optionnel : rafraîchir les données).
  final VoidCallback? onRetry;

  @override
  State<ConnectivityBanner> createState() => _ConnectivityBannerState();
}

class _ConnectivityBannerState extends State<ConnectivityBanner> {
  bool _isChecking = false;

  Future<void> _retry() async {
    if (_isChecking) return;
    setState(() => _isChecking = true);
    await Connectivity().checkConnectivity();
    if (mounted) {
      setState(() => _isChecking = false);
      widget.onRetry?.call();
    }
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<ConnectivityResult>>(
      stream: Connectivity().onConnectivityChanged,
      builder: (context, snapshot) {
        final results = snapshot.data;
        final isOffline = results != null &&
            results.isNotEmpty &&
            results.every((r) => r == ConnectivityResult.none);
        if (!isOffline) return const SizedBox.shrink();
        return Material(
          color: AppTheme.primaryOrange.withOpacity(0.95),
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Row(
                children: [
                  const Icon(Icons.wifi_off_rounded, color: Colors.white, size: 22),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Pas de connexion. Vérifiez votre réseau ou réessayez.',
                      style: GoogleFonts.poppins(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  Semantics(
                    button: true,
                    label: 'Réessayer la connexion',
                    child: TextButton(
                      onPressed: _isChecking ? null : _retry,
                      style: TextButton.styleFrom(
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        minimumSize: const Size(48, 48),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      child: _isChecking
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                          )
                        : const Text('Réessayer'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
