import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../../core/utils/responsive_helper.dart';
import 'active_ride_tokens.dart';

/// Boutons bas de feuille : arrêt intermédiaire + annuler.
class ActionButtons extends StatelessWidget {
  const ActionButtons({
    super.key,
    required this.onAddStop,
    required this.onCancel,
    this.isCancelling = false,
  });

  final VoidCallback onAddStop;
  final VoidCallback onCancel;
  final bool isCancelling;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final stackVertically =
        width < 380 || ResponsiveHelper.isVerySmallScreen(context);
    final buttonHeight = ResponsiveHelper.isVerySmallScreen(context) ? 48.0 : 52.0;
    final stopLabel = width < 340 ? 'Arrêt' : 'Arrêt intermédiaire';
    final cancelLabel = isCancelling
        ? 'Annulation...'
        : (width < 340 ? 'Annuler' : 'Annuler la course');

    final stopButton = SizedBox(
      height: buttonHeight,
      width: stackVertically ? double.infinity : null,
      child: OutlinedButton.icon(
        onPressed: onAddStop,
        icon: const Icon(Icons.add_rounded, size: 20),
        label: Text(
          stopLabel,
          style: GoogleFonts.poppins(
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        style: OutlinedButton.styleFrom(
          foregroundColor: ActiveRideTokens.textPrimary,
          backgroundColor: Colors.white,
          side: const BorderSide(color: ActiveRideTokens.line, width: 1.5),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(ActiveRideTokens.softRadius),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 10),
        ),
      ),
    );

    final cancelButton = SizedBox(
      height: buttonHeight,
      width: stackVertically ? double.infinity : null,
      child: FilledButton.icon(
        onPressed: isCancelling ? null : onCancel,
        icon: isCancelling
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              )
            : const Icon(Icons.close_rounded, size: 20),
        label: Text(
          cancelLabel,
          style: GoogleFonts.poppins(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: Colors.white,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        style: FilledButton.styleFrom(
          backgroundColor: ActiveRideTokens.dangerRed,
          disabledBackgroundColor:
              ActiveRideTokens.dangerRed.withValues(alpha: 0.5),
          foregroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(ActiveRideTokens.softRadius),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 10),
        ),
      ),
    );

    if (stackVertically) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          stopButton,
          const SizedBox(height: 10),
          cancelButton,
        ],
      );
    }

    return Row(
      children: [
        Expanded(child: stopButton),
        const SizedBox(width: 12),
        Expanded(child: cancelButton),
      ],
    );
  }
}
