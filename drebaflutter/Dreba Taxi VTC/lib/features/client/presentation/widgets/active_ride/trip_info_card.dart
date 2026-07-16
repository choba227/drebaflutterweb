import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';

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

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(ActiveRideTokens.cardRadius),
        border: Border.all(color: ActiveRideTokens.line),
      ),
      child: Row(
        children: [
          Expanded(
            child: _ColumnStat(
              label: 'Montant estimé',
              value: amountText,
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
                        fontSize: 11,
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
            ),
          ),
          Container(width: 1, height: 48, color: ActiveRideTokens.line),
          Expanded(
            child: _ColumnStat(
              label: 'Durée estimée',
              value: durationText,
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
    this.valueColor,
    this.footer,
  });

  final String label;
  final String value;
  final Color? valueColor;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: Column(
        children: [
          Text(
            label,
            style: GoogleFonts.poppins(
              fontSize: 11,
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
              fontSize: 15,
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
