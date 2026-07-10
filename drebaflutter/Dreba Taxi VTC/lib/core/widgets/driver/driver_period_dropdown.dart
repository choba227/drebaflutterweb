import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../theme/app_theme.dart';
import '../../utils/driver_booking_earnings_helper.dart';
import '../../utils/haptic_feedback_helper.dart';

/// Petit bouton déroulant élégant pour filtrer la période d'activité chauffeur.
class DriverPeriodDropdown extends StatelessWidget {
  const DriverPeriodDropdown({
    super.key,
    required this.value,
    required this.onChanged,
    this.lightOnGold = false,
  });

  final DriverEarningsPeriod value;
  final ValueChanged<DriverEarningsPeriod> onChanged;

  /// Style clair pour fond dégradé or (carte revenus Accueil).
  final bool lightOnGold;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final bg = lightOnGold
        ? Colors.white.withValues(alpha: 0.92)
        : (isDark
            ? AppTheme.darkSurfaceContainer
            : Colors.white);
    final border = lightOnGold
        ? Colors.transparent
        : (isDark ? AppTheme.darkBorder : AppTheme.grey200);
    final fg = lightOnGold
        ? AppTheme.primaryBlack
        : theme.colorScheme.onSurface;
    final iconColor = lightOnGold
        ? AppTheme.primaryBlack.withValues(alpha: 0.7)
        : AppTheme.accentGold;

    return Material(
      color: bg,
      elevation: lightOnGold ? 0 : 0.5,
      shadowColor: Colors.black26,
      borderRadius: BorderRadius.circular(10),
      child: PopupMenuButton<DriverEarningsPeriod>(
        tooltip: 'Filtrer la période',
        offset: const Offset(0, 36),
        padding: EdgeInsets.zero,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        onSelected: (period) {
          HapticFeedbackHelper.selection();
          onChanged(period);
        },
        itemBuilder: (context) => DriverEarningsPeriod.values.map((period) {
          final selected = period == value;
          return PopupMenuItem<DriverEarningsPeriod>(
            value: period,
            height: 40,
            child: Row(
              children: [
                Icon(
                  selected
                      ? Icons.radio_button_checked_rounded
                      : Icons.radio_button_off_rounded,
                  size: 16,
                  color: selected ? AppTheme.accentGold : AppTheme.grey500,
                ),
                const SizedBox(width: 10),
                Text(
                  DriverBookingEarningsHelper.periodLabel(period),
                  style: GoogleFonts.poppins(
                    fontSize: 13,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                    color: selected
                        ? AppTheme.accentGold
                        : theme.colorScheme.onSurface,
                  ),
                ),
              ],
            ),
          );
        }).toList(),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: border),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.calendar_today_rounded, size: 13, color: iconColor),
              const SizedBox(width: 6),
              Text(
                DriverBookingEarningsHelper.periodLabel(value),
                style: GoogleFonts.poppins(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: fg,
                ),
              ),
              const SizedBox(width: 4),
              Icon(Icons.keyboard_arrow_down_rounded, size: 18, color: fg),
            ],
          ),
        ),
      ),
    );
  }
}
