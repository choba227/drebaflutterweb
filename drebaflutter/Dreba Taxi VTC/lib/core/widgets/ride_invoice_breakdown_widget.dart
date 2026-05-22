import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../models/ride_invoice_model.dart';
import '../theme/app_theme.dart';

/// Détail facture course (lignes tarifaires + montants à régulariser).
class RideInvoiceBreakdownWidget extends StatelessWidget {
  const RideInvoiceBreakdownWidget({
    super.key,
    required this.invoice,
    this.outstandingLines = const [],
    this.outstandingTotal = 0,
    this.tipAmount = 0,
    this.showTitle = true,
  });

  final RideInvoice invoice;
  final List<Map<String, dynamic>> outstandingLines;
  final double outstandingTotal;
  final double tipAmount;
  final bool showTitle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final borderColor = isDark ? AppTheme.darkBorder : AppTheme.grey200;
    final muted = isDark ? AppTheme.darkTextSecondary : AppTheme.grey600;

    final rideFare = invoice.rideFareAmount ?? invoice.finalPrice;
    final total = invoice.clientTotalCharged ??
        (rideFare + outstandingTotal + tipAmount);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isDark ? AppTheme.darkSurfaceContainer : AppTheme.grey50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (showTitle) ...[
            Row(
              children: [
                Icon(Icons.receipt_long_rounded,
                    size: 20, color: AppTheme.primaryOrange),
                const SizedBox(width: 8),
                Text(
                  'Détail de la facture',
                  style: GoogleFonts.poppins(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
          ],
          _line('Prise en charge (base)', rideFare > 0 ? invoice.baseFare : 0),
          _line(
            'Distance (${invoice.distanceKm.toStringAsFixed(1)} km)',
            invoice.distanceAmount,
          ),
          if (invoice.promoDiscount > 0)
            _line('Réduction promo', -invoice.promoDiscount, isDiscount: true),
          if (outstandingLines.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              'À régulariser (annulation précédente)',
              style: GoogleFonts.poppins(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppTheme.primaryOrange,
              ),
            ),
            const SizedBox(height: 4),
            ...outstandingLines.map((line) {
              final amt = (line['amount'] as num?)?.toDouble() ?? 0.0;
              final label = line['label']?.toString() ?? 'Frais';
              return _line(label, amt);
            }),
          ] else if (outstandingTotal > 0)
            _line('Montants à régulariser', outstandingTotal),
          if (tipAmount > 0) _line('Pourboire', tipAmount),
          const Divider(height: 20),
          _line(
            'Total à payer',
            total,
            isTotal: true,
          ),
          const SizedBox(height: 6),
          Text(
            'Course : ${rideFare.toStringAsFixed(0)} FCFA'
            '${outstandingTotal > 0 ? ' + régularisation ${outstandingTotal.toStringAsFixed(0)} FCFA' : ''}',
            style: GoogleFonts.poppins(fontSize: 11, color: muted),
          ),
        ],
      ),
    );
  }

  Widget _line(String label, double amount,
      {bool isTotal = false, bool isDiscount = false}) {
    final color = isTotal
        ? AppTheme.primaryOrange
        : (isDiscount ? Colors.green.shade700 : null);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Text(
              label,
              style: GoogleFonts.poppins(
                fontSize: isTotal ? 14 : 13,
                fontWeight: isTotal ? FontWeight.w700 : FontWeight.w500,
                color: color,
              ),
            ),
          ),
          Text(
            '${isDiscount && amount > 0 ? '−' : ''}${amount.abs().toStringAsFixed(0)} FCFA',
            style: GoogleFonts.poppins(
              fontSize: isTotal ? 16 : 13,
              fontWeight: isTotal ? FontWeight.w700 : FontWeight.w600,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}
