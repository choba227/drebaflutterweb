import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../../core/theme/app_theme.dart';
import '../../../../../core/utils/haptic_feedback_helper.dart';
import 'active_ride_tokens.dart';

/// Feuille d'assistance (partage, police, objet perdu, maps).
Future<void> showActiveRideAssistanceSheet({
  required BuildContext context,
  required VoidCallback onShare,
  required VoidCallback onPolice,
  required VoidCallback onLostItem,
  required VoidCallback onOpenMaps,
}) {
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    builder: (ctx) {
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(ActiveRideTokens.sheetRadius),
              boxShadow: ActiveRideTokens.softShadow(upward: true),
            ),
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: ActiveRideTokens.dragWidth,
                    height: ActiveRideTokens.dragHeight,
                    decoration: BoxDecoration(
                      color: ActiveRideTokens.timelineTrack,
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  'Assistance',
                  style: GoogleFonts.poppins(
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                    color: ActiveRideTokens.textPrimary,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Besoin d\'aide pendant votre trajet ?',
                  style: GoogleFonts.poppins(
                    fontSize: 13,
                    color: ActiveRideTokens.textSecondary,
                  ),
                ),
                const SizedBox(height: 16),
                _AssistanceTile(
                  icon: Icons.share_location_rounded,
                  color: AppTheme.accentGold,
                  title: 'Partager mon trajet',
                  subtitle: 'Envoyer un lien de suivi en direct',
                  onTap: () {
                    Navigator.of(ctx).pop();
                    onShare();
                  },
                ),
                _AssistanceTile(
                  icon: Icons.local_police_rounded,
                  color: ActiveRideTokens.dangerRed,
                  title: 'Appeler la police',
                  subtitle: 'Composer le 17',
                  onTap: () {
                    Navigator.of(ctx).pop();
                    onPolice();
                  },
                ),
                _AssistanceTile(
                  icon: Icons.inventory_2_rounded,
                  color: AppTheme.accentGold,
                  title: 'Objet perdu',
                  subtitle: 'Signaler un objet oublié',
                  onTap: () {
                    Navigator.of(ctx).pop();
                    onLostItem();
                  },
                ),
                _AssistanceTile(
                  icon: Icons.map_outlined,
                  color: ActiveRideTokens.textPrimary,
                  title: 'Ouvrir dans Maps',
                  subtitle: 'Navigation externe',
                  onTap: () {
                    Navigator.of(ctx).pop();
                    onOpenMaps();
                  },
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}

class _AssistanceTile extends StatelessWidget {
  const _AssistanceTile({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: ActiveRideTokens.chipBg,
        borderRadius: BorderRadius.circular(ActiveRideTokens.softRadius),
        child: InkWell(
          onTap: () {
            HapticFeedbackHelper.light();
            onTap();
          },
          borderRadius: BorderRadius.circular(ActiveRideTokens.softRadius),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(icon, color: color, size: 22),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: GoogleFonts.poppins(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: ActiveRideTokens.textPrimary,
                        ),
                      ),
                      Text(
                        subtitle,
                        style: GoogleFonts.poppins(
                          fontSize: 12,
                          color: ActiveRideTokens.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(
                  Icons.chevron_right_rounded,
                  color: ActiveRideTokens.textSecondary,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
