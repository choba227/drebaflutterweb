import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';

import '../../../../../core/utils/responsive_helper.dart';
import 'active_ride_tokens.dart';

/// Montant / distance / durée de la course.
class TripInfoCard extends StatelessWidget {
  const TripInfoCard({
    super.key,
    required this.amountFcfa,
    required this.paymentLabel,
    this.distanceKm,
    this.durationMin,
    this.paymentIcon = Icons.account_balance_wallet_rounded,
  });

  final double? amountFcfa;
  final String paymentLabel;
  final IconData paymentIcon;
  final double? distanceKm;
  final int? durationMin;

  @override
  Widget build(BuildContext context) {
    final numberFormat = NumberFormat('#,###', 'fr');
    final amountText = amountFcfa != null && amountFcfa! > 0
        ? '${numberFormat.format(amountFcfa!.round())} FCFA'
        : '— FCFA';
    final distanceText = distanceKm != null
        ? '${distanceKm!.toStringAsFixed(distanceKm! >= 10 ? 0 : 1)} km'
        : '—';
    final durationText = durationMin != null ? '$durationMin min' : '—';
    final compact = ResponsiveHelper.isVerySmallScreen(context);
    final valueSize = compact ? 13.0 : 15.0;
    final labelSize = compact ? 10.0 : 11.0;

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 4 : 8,
        vertical: compact ? 12 : 16,
      ),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(ActiveRideTokens.cardRadius),
        border: Border.all(color: ActiveRideTokens.line),
      ),
      child: Row(
        children: [
          Expanded(
            child: _ColumnStat(
              label: compact ? 'Montant' : 'Montant estimé',
              value: amountText,
              labelSize: labelSize,
              valueSize: valueSize,
              valueColor: ActiveRideTokens.safetyGreen,
              footer: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    paymentIcon,
                    size: 14,
                    color: ActiveRideTokens.safetyGreen,
                  ),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      paymentLabel,
                      style: GoogleFonts.poppins(
                        fontSize: labelSize,
                        fontWeight: FontWeight.w500,
                        color: ActiveRideTokens.textSecondary,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                    ),
                  ),
                ],
              ),
            ),
          ),
          Container(width: 1, height: 48, color: ActiveRideTokens.line),
          Expanded(
            child: _ColumnStat(
              label: 'Distance',
              value: distanceText,
              labelSize: labelSize,
              valueSize: valueSize,
            ),
          ),
          Container(width: 1, height: 48, color: ActiveRideTokens.line),
          Expanded(
            child: _ColumnStat(
              label: compact ? 'Durée' : 'Durée estimée',
              value: durationText,
              labelSize: labelSize,
              valueSize: valueSize,
            ),
          ),
        ],
      ),
    );
  }
}

class _ColumnStat extends StatelessWidget {
  const _ColumnStat({
    required this.label,
    required this.value,
    required this.labelSize,
    required this.valueSize,
    this.valueColor,
    this.footer,
  });

  final String label;
  final String value;
  final double labelSize;
  final double valueSize;
  final Color? valueColor;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Column(
        children: [
          Text(
            label,
            style: GoogleFonts.poppins(
              fontSize: labelSize,
              fontWeight: FontWeight.w500,
              color: ActiveRideTokens.textSecondary,
            ),
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 6),
          Text(
            value,
            style: GoogleFonts.poppins(
              fontSize: valueSize,
              fontWeight: FontWeight.w700,
              color: valueColor ?? ActiveRideTokens.textPrimary,
              height: 1.2,
            ),
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          if (footer != null) ...[
            const SizedBox(height: 6),
            footer!,
          ],
        ],
      ),
    );
  }
}
