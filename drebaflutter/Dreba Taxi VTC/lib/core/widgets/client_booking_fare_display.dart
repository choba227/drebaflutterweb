import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';

import '../models/booking_model.dart';
import '../theme/app_theme.dart';
import '../utils/locked_price_helper.dart';

/// Affichage tarif client : prix contractuel en grand, devis initial en petit si différent.
class ClientBookingFareDisplay extends StatelessWidget {
  const ClientBookingFareDisplay({
    super.key,
    required this.booking,
    this.mainFontSize = 28,
    this.align = TextAlign.start,
  });

  final Booking booking;
  final double mainFontSize;
  final TextAlign align;

  @override
  Widget build(BuildContext context) {
    final contract = LockedPriceHelper.contractPrice(booking);
    final estimated = booking.estimatedPrice;
    final numberFormat = NumberFormat('#,###', 'fr');

    if (contract == null && estimated == null) {
      return Text(
        '— FCFA',
        textAlign: align,
        style: GoogleFonts.poppins(
          fontSize: mainFontSize,
          fontWeight: FontWeight.w700,
        ),
      );
    }

    final main = contract ?? estimated!;
    final showQuote = estimated != null &&
        contract != null &&
        (estimated - contract).abs() > 1;

    return Column(
      crossAxisAlignment: align == TextAlign.end
          ? CrossAxisAlignment.end
          : CrossAxisAlignment.start,
      children: [
        Text(
          '${numberFormat.format(main.round())} FCFA',
          textAlign: align,
          style: GoogleFonts.poppins(
            fontSize: mainFontSize,
            fontWeight: FontWeight.w700,
            color: Theme.of(context).colorScheme.onSurface,
          ),
        ),
        if (showQuote)
          Text(
            'Devis initial : ${numberFormat.format(estimated.round())} FCFA',
            textAlign: align,
            style: GoogleFonts.poppins(
              fontSize: 12,
              color: AppTheme.grey600,
            ),
          ),
      ],
    );
  }
}
