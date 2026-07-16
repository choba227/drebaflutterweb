import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'active_ride_tokens.dart';

/// Bannière sécurité — trajet suivi en temps réel.
class SafetyCard extends StatelessWidget {
  const SafetyCard({super.key, required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: ActiveRideTokens.safetyBg,
      borderRadius: BorderRadius.circular(ActiveRideTokens.softRadius),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(ActiveRideTokens.softRadius),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          child: Row(
            children: [
              Icon(
                Icons.verified_user_rounded,
                color: ActiveRideTokens.safetyGreen,
                size: 28,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Votre sécurité est notre priorité',
                      style: GoogleFonts.poppins(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: ActiveRideTokens.textPrimary,
                        height: 1.25,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Ce trajet est suivi en temps réel.',
                      style: GoogleFonts.poppins(
                        fontSize: 12,
                        fontWeight: FontWeight.w400,
                        color: ActiveRideTokens.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.chevron_right_rounded,
                color: ActiveRideTokens.textSecondary,
                size: 24,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
