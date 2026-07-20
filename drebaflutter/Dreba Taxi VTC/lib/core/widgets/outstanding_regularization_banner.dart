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

  void _showFloatingSnack(
    String message, {
    Color background = AppTheme.primaryBlack,
  }) {
    final messenger = ScaffoldMessenger.maybeOf(context);
    messenger?.showSnackBar(
      SnackBar(
        content: Text(
          message,
          style: GoogleFonts.poppins(fontWeight: FontWeight.w500),
        ),
        backgroundColor: background,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        duration: const Duration(seconds: 3),
      ),
    );
  }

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
          _showFloatingSnack(
            '${result.amount.toStringAsFixed(0)} FCFA régularisés',
          );
          widget.onPaid?.call();
        }
        return;
      }

      _showFloatingSnack(
        result.errorMessage ??
            'Paiement impossible. Le montant restera sur la prochaine course.',
        background: result.insufficientBalance
            ? AppTheme.primaryBlack
            : AppTheme.errorRed,
      );
    } finally {
      if (mounted) setState(() => _paying = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.amountFcfa <= 0) return const SizedBox.shrink();

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final amount = widget.amountFcfa.toStringAsFixed(0);
    final message = widget.compact
        ? '$amount FCFA à régulariser — payez maintenant ou sur cette course.'
        : '$amount FCFA dus (annulation). Payez via portefeuille ou sur la prochaine course.';

    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(widget.compact ? 12 : 14),
      decoration: BoxDecoration(
        color: isDark ? AppTheme.darkCard : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark ? AppTheme.darkBorder : AppTheme.grey200,
        ),
        boxShadow: isDark
            ? null
            : [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.06),
                  blurRadius: 16,
                  offset: const Offset(0, 4),
                ),
              ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: widget.compact ? 40 : 44,
                height: widget.compact ? 40 : 44,
                decoration: const BoxDecoration(
                  color: AppTheme.primaryBlack,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.receipt_long_rounded,
                  color: Colors.white,
                  size: widget.compact ? 20 : 22,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Montant à régulariser',
                      style: GoogleFonts.poppins(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: isDark
                            ? Theme.of(context).colorScheme.onSurface
                            : AppTheme.primaryBlack,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      message,
                      style: GoogleFonts.poppins(
                        fontSize: 12,
                        height: 1.35,
                        color: isDark
                            ? AppTheme.darkTextSecondary
                            : AppTheme.grey700,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 40,
            child: ElevatedButton(
              onPressed: _paying ? null : _onPayPressed,
              style: ElevatedButton.styleFrom(
                backgroundColor:
                    isDark ? Colors.white : AppTheme.primaryBlack,
                foregroundColor:
                    isDark ? AppTheme.primaryBlack : Colors.white,
                disabledBackgroundColor: AppTheme.grey300,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(24),
                ),
              ),
              child: _paying
                  ? SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: isDark
                            ? AppTheme.primaryBlack
                            : Colors.white,
                      ),
                    )
                  : Text(
                      'Payer $amount FCFA',
                      style: GoogleFonts.poppins(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}
