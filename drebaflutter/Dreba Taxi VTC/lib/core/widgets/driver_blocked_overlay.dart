import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../theme/app_theme.dart';
import '../utils/dreba_support.dart';

/// Écran affiché lorsque le compte chauffeur est bloqué.
class DriverBlockedOverlay extends StatelessWidget {
  const DriverBlockedOverlay({
    super.key,
    this.blockMessage,
    this.blockReason,
    this.driverId,
    this.driverName,
  });

  final String? blockMessage;
  final String? blockReason;
  final String? driverId;
  final String? driverName;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final defaultMessage =
        'Votre compte est temporairement suspendu. Pour continuer à utiliser Dréba VTC, '
        'contactez notre équipe support.';

    return Material(
      color: theme.scaffoldBackgroundColor,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.no_accounts_rounded,
                  size: 72, color: AppTheme.errorRed.withOpacity(0.9)),
              const SizedBox(height: 24),
              Text(
                'Compte suspendu',
                textAlign: TextAlign.center,
                style: GoogleFonts.poppins(
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                blockMessage ?? defaultMessage,
                textAlign: TextAlign.center,
                style: GoogleFonts.poppins(
                  fontSize: 15,
                  height: 1.5,
                  color: theme.colorScheme.onSurface.withOpacity(0.85),
                ),
              ),
              const SizedBox(height: 32),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: () => DrebaSupport.call(),
                  icon: const Icon(Icons.phone),
                  label: const Text('Appeler Dréba'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.primaryGreen,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () {
                    final name = driverName ?? 'Chauffeur';
                    final id = driverId ?? '';
                    final reason = blockReason ?? 'suspension';
                    DrebaSupport.openWhatsApp(
                      message: DrebaSupport.unblockRequestMessage(
                        driverId: id,
                        driverName: name,
                        reason: reason,
                      ),
                    );
                  },
                  icon: const Icon(Icons.chat),
                  label: const Text('Contacter via WhatsApp'),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 14),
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
