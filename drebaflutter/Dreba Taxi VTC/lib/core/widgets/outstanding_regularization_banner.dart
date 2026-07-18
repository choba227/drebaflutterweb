import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../services/client_outstanding_service.dart';
import '../theme/app_theme.dart';
import '../utils/haptic_feedback_helper.dart';

/// Bannière « montant à régulariser » + bouton Payer (wallet).
class OutstandingRegularizationBanner extends StatefulWidget {
  const OutstandingRegularizationBanner({
    super.key,
    required this.amountFcfa,
    this.clientId,
    this.phoneE164,
    this.onPaid,
    this.compact = false,
  });

  final double amountFcfa;
  final String? clientId;
  final String? phoneE164;
  final VoidCallback? onPaid;
  final bool compact;

  @override
  State<OutstandingRegularizationBanner> createState() =>
      _OutstandingRegularizationBannerState();
}

class _OutstandingRegularizationBannerState
    extends State<OutstandingRegularizationBanner> {
  bool _paying = false;

  Future<void> _onPayPressed() async {
    if (_paying) return;
    setState(() => _paying = true);
    HapticFeedbackHelper.selection();
    try {
      final result = await ClientOutstandingService.payOutstandingFromWallet(
        clientId: widget.clientId,
        phoneE164: widget.phoneE164,
      );
      if (!mounted) return;

      if (result.success) {
        if (result.amount > 0) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'Régularisation de ${result.amount.toStringAsFixed(0)} FCFA '
                'payée via votre portefeuille.',
              ),
              backgroundColor: AppTheme.primaryOrange,
            ),
          );
          widget.onPaid?.call();
        }
        return;
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            result.errorMessage ??
                'Impossible de payer maintenant. Le montant restera '
                    'sur la prochaine facture de course.',
          ),
          backgroundColor: result.insufficientBalance
              ? AppTheme.primaryOrange
              : AppTheme.errorRed,
          duration: const Duration(seconds: 5),
        ),
      );
    } finally {
      if (mounted) setState(() => _paying = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.amountFcfa <= 0) return const SizedBox.shrink();

    final theme = Theme.of(context);
    final message = widget.compact
        ? '${widget.amountFcfa.toStringAsFixed(0)} FCFA seront ajoutés à la facture '
            'de cette course (hors prix course verrouillé). Ou payez maintenant.'
        : '${widget.amountFcfa.toStringAsFixed(0)} FCFA à régulariser '
            '(annulation précédente). Payez via portefeuille, ou ce montant '
            'sera ajouté automatiquement à la facture de votre prochaine course '
            '(en plus du prix course verrouillé).';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppTheme.primaryOrange.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: AppTheme.primaryOrange.withValues(alpha: 0.45),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.receipt_long_rounded,
                color: AppTheme.primaryOrange,
                size: widget.compact ? 20 : 22,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Montants à régulariser',
                      style: GoogleFonts.poppins(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.primaryOrange,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      message,
                      style: GoogleFonts.poppins(
                        fontSize: 12,
                        height: 1.35,
                        color: theme.colorScheme.onSurface,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerRight,
            child: SizedBox(
              height: 36,
              child: FilledButton.icon(
                onPressed: _paying ? null : _onPayPressed,
                icon: _paying
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.account_balance_wallet_rounded, size: 18),
                label: Text(
                  _paying ? 'Paiement…' : 'Payer',
                  style: GoogleFonts.poppins(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                style: FilledButton.styleFrom(
                  backgroundColor: AppTheme.primaryOrange,
                  foregroundColor: AppTheme.primaryBlack,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
