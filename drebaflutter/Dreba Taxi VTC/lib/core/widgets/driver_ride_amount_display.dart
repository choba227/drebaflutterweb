import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';

import '../theme/app_theme.dart';

/// Affichage chauffeur : net en grand, montant course TTC en petit.
class DriverRideAmountDisplay extends StatelessWidget {
  final double? netAmount;
  final double? grossAmount;
  final bool showPlusPrefix;
  final bool muted;
  final double netFontSize;
  final double grossFontSize;

  const DriverRideAmountDisplay({
    super.key,
    required this.netAmount,
    this.grossAmount,
    this.showPlusPrefix = false,
    this.muted = false,
    this.netFontSize = 20,
    this.grossFontSize = 11,
  });

  static final _numberFormat = NumberFormat('#,###', 'fr');

  @override
  Widget build(BuildContext context) {
    if (netAmount == null && grossAmount == null) {
      return const SizedBox.shrink();
    }

    final netColor = muted
        ? AppTheme.grey500
        : (showPlusPrefix ? AppTheme.primaryGreen : AppTheme.accentGold);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        if (netAmount != null)
          Text(
            '${showPlusPrefix ? '+' : ''}${_numberFormat.format(netAmount!.round())} FCFA',
            style: GoogleFonts.poppins(
              fontSize: netFontSize,
              fontWeight: FontWeight.w700,
              color: netColor,
            ),
          ),
        if (grossAmount != null) ...[
          const SizedBox(height: 2),
          Text(
            'Course : ${_numberFormat.format(grossAmount!.round())} FCFA',
            style: GoogleFonts.poppins(
              fontSize: grossFontSize,
              color: AppTheme.grey600,
            ),
          ),
        ],
      ],
    );
  }
}
