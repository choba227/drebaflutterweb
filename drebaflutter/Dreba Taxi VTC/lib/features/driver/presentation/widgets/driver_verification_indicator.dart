import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../core/theme/app_theme.dart';

enum DriverVerificationState {
  idle,
  checking,
  valid,
  invalid,
  error,
}

/// Voyant de vérification (temps réel) pour l'inscription chauffeur.
class DriverVerificationIndicator extends StatelessWidget {
  final DriverVerificationState state;
  final String? message;
  final String idleHint;

  const DriverVerificationIndicator({
    super.key,
    required this.state,
    this.message,
    this.idleHint = 'Saisissez les informations pour lancer la vérification.',
  });

  Color get _backgroundColor {
    switch (state) {
      case DriverVerificationState.valid:
        return const Color(0xFFE8F5E9);
      case DriverVerificationState.invalid:
        return const Color(0xFFFFEBEE);
      case DriverVerificationState.error:
        return const Color(0xFFFFF3E0);
      case DriverVerificationState.checking:
        return const Color(0xFFE3F2FD);
      case DriverVerificationState.idle:
        return AppTheme.grey100;
    }
  }

  Color get _borderColor {
    switch (state) {
      case DriverVerificationState.valid:
        return AppTheme.primaryGreen;
      case DriverVerificationState.invalid:
        return AppTheme.errorRed;
      case DriverVerificationState.error:
        return AppTheme.primaryOrange;
      case DriverVerificationState.checking:
        return Colors.blue;
      case DriverVerificationState.idle:
        return AppTheme.grey300;
    }
  }

  Color get _dotColor {
    switch (state) {
      case DriverVerificationState.valid:
        return AppTheme.primaryGreen;
      case DriverVerificationState.invalid:
        return AppTheme.errorRed;
      case DriverVerificationState.error:
        return AppTheme.primaryOrange;
      case DriverVerificationState.checking:
        return Colors.blue;
      case DriverVerificationState.idle:
        return AppTheme.grey500;
    }
  }

  String get _title {
    switch (state) {
      case DriverVerificationState.valid:
        return 'Vérifié';
      case DriverVerificationState.invalid:
        return 'Non conforme';
      case DriverVerificationState.error:
        return 'Vérification indisponible';
      case DriverVerificationState.checking:
        return 'Vérification en cours…';
      case DriverVerificationState.idle:
        return 'En attente de vérification';
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = message ?? idleHint;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: _backgroundColor,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: _borderColor.withValues(alpha: 0.55)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (state == DriverVerificationState.checking)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: SizedBox(
                width: 14,
                height: 14,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: _dotColor,
                ),
              ),
            )
          else
            Container(
              width: 12,
              height: 12,
              margin: const EdgeInsets.only(top: 3),
              decoration: BoxDecoration(
                color: _dotColor,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: _dotColor.withValues(alpha: 0.45),
                    blurRadius: 6,
                    spreadRadius: 1,
                  ),
                ],
              ),
            ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _title,
                  style: GoogleFonts.poppins(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  text,
                  style: GoogleFonts.poppins(
                    fontSize: 12,
                    height: 1.3,
                    color: AppTheme.grey700,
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
