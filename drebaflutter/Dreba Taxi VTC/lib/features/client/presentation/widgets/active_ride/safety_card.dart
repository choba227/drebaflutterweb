import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../../core/theme/app_theme.dart';
import '../../../../../core/utils/responsive_helper.dart';
import 'active_ride_tokens.dart';

/// Bannière sécurité — nudge blanc (tap → assistance).
class SafetyCard extends StatelessWidget {
  const SafetyCard({super.key, required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final compact = ResponsiveHelper.isVerySmallScreen(context);
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(ActiveRideTokens.softRadius),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(ActiveRideTokens.softRadius),
        child: Ink(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(ActiveRideTokens.softRadius),
            border: Border.all(color: AppTheme.grey200),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.05),
                blurRadius: 12,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: compact ? 12 : 14,
              vertical: compact ? 12 : 14,
            ),
            child: Row(
              children: [
                Container(
                  width: compact ? 40 : 44,
                  height: compact ? 40 : 44,
                  decoration: const BoxDecoration(
                    color: AppTheme.primaryBlack,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.verified_user_rounded,
                    color: Colors.white,
                    size: compact ? 20 : 22,
                  ),
                ),
                SizedBox(width: compact ? 10 : 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        compact
                            ? 'Sécurité prioritaire'
                            : 'Votre sécurité est notre priorité',
                        style: GoogleFonts.poppins(
                          fontSize: compact ? 13 : 14,
                          fontWeight: FontWeight.w700,
                          color: ActiveRideTokens.textPrimary,
                          height: 1.25,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Ce trajet est suivi en temps réel.',
                        style: GoogleFonts.poppins(
                          fontSize: compact ? 11 : 12,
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
      ),
    );
  }
}
