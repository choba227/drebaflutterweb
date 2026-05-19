import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../../core/theme/app_theme.dart';

/// Indicateur de connexion internet, design moderne et discret.
class ConnectionStatusChip extends StatelessWidget {
  final bool? isConnected;
  final VoidCallback onRetry;

  const ConnectionStatusChip({
    super.key,
    required this.isConnected,
    required this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final checking = isConnected == null;
    if (isConnected == true) return const SizedBox.shrink();

    final chipBg = checking
        ? (isDark ? AppTheme.darkCard : AppTheme.grey100)
        : AppTheme.errorRed.withOpacity(0.08);
    final borderColor = checking
        ? (isDark ? AppTheme.darkBorder : AppTheme.grey200)
        : AppTheme.errorRed.withOpacity(0.2);
    final progressColor = isDark ? AppTheme.darkTextTertiary : AppTheme.grey500;
    final textColor = checking
        ? (isDark ? AppTheme.darkTextSecondary : AppTheme.grey600)
        : AppTheme.errorRed;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: chipBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor, width: 1),
      ),
      child: Row(
        children: [
          if (checking)
            SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                valueColor: AlwaysStoppedAnimation<Color>(progressColor),
              ),
            )
          else
            Icon(
              Icons.wifi_off_rounded,
              size: 20,
              color: AppTheme.errorRed.withOpacity(0.9),
            ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              checking ? 'Vérification...' : 'Pas de connexion',
              style: GoogleFonts.poppins(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: textColor,
              ),
              overflow: TextOverflow.ellipsis,
              maxLines: 1,
            ),
          ),
          TextButton(
            onPressed: onRetry,
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: Text(
              'Réessayer',
              style: GoogleFonts.poppins(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: AppTheme.accentGold,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
