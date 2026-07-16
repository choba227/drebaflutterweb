import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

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
    return Row(
      children: [
        Expanded(
          child: SizedBox(
            height: 52,
            child: OutlinedButton.icon(
              onPressed: onAddStop,
              icon: const Icon(Icons.add_rounded, size: 20),
              label: Text(
                'Arrêt intermédiaire',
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
                  borderRadius:
                      BorderRadius.circular(ActiveRideTokens.softRadius),
                ),
                padding: const EdgeInsets.symmetric(horizontal: 10),
              ),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: SizedBox(
            height: 52,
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
                isCancelling ? 'Annulation...' : 'Annuler la course',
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
                  borderRadius:
                      BorderRadius.circular(ActiveRideTokens.softRadius),
                ),
                padding: const EdgeInsets.symmetric(horizontal: 10),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
