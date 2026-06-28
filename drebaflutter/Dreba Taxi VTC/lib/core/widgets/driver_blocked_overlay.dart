import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../theme/app_theme.dart';
import '../utils/dreba_support.dart';

/// Écran affiché lorsqu'un compte client ou chauffeur est bloqué.
class AccountBlockedOverlay extends StatelessWidget {
  const AccountBlockedOverlay({
    super.key,
    required this.userRole,
    this.blockMessage,
    this.blockReason,
    this.userId,
    this.userName,
    this.userPhone,
    this.cancellationCount,
    this.lastBookingId,
    this.lastCancelReason,
  });

  /// `client` ou `driver`
  final String userRole;
  final String? blockMessage;
  final String? blockReason;
  final String? userId;
  final String? userName;
  final String? userPhone;
  final int? cancellationCount;
  final String? lastBookingId;
  final String? lastCancelReason;

  bool get _isClient => userRole == 'client';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final defaultMessage = _isClient
        ? 'Votre compte client est temporairement suspendu après plusieurs annulations. '
            'Contactez Dréba pour le débloquer.'
        : 'Votre compte chauffeur est temporairement suspendu. '
            'Contactez Dréba pour continuer à utiliser l\'application.';

    return Material(
      color: theme.scaffoldBackgroundColor,
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const SizedBox(height: 24),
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
                  onPressed: _openWhatsApp,
                  icon: const Icon(Icons.chat),
                  label: const Text('Demander le déblocage (WhatsApp)'),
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

  void _openWhatsApp() {
    final name = userName ?? (_isClient ? 'Client' : 'Chauffeur');
    final id = userId ?? '';
    final reason = blockReason ?? 'suspension';

    if (_isClient) {
      DrebaSupport.openWhatsApp(
        message: DrebaSupport.clientUnblockRequestMessage(
          clientId: id,
          clientName: name,
          clientPhone: userPhone ?? id,
          reason: reason,
          cancellationCount: cancellationCount,
          lastBookingId: lastBookingId,
          lastCancelReason: lastCancelReason,
        ),
      );
      return;
    }

    DrebaSupport.openWhatsApp(
      message: DrebaSupport.unblockRequestMessage(
        driverId: id,
        driverName: name,
        reason: reason,
      ),
    );
  }
}

/// Alias rétrocompatible chauffeur.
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
    return AccountBlockedOverlay(
      userRole: 'driver',
      blockMessage: blockMessage,
      blockReason: blockReason,
      userId: driverId,
      userName: driverName,
    );
  }
}
