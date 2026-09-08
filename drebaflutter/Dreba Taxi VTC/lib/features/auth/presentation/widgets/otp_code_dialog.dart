import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../../core/config/otp_sms_config.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/recaptcha_web_hint.dart';
import 'otp_pin_input.dart';

/// Dialog pour saisir le code SMS reçu (Phone Auth / MFA).
class OtpCodeDialog extends StatefulWidget {
  const OtpCodeDialog({
    super.key,
    required this.phoneNumber,
    required this.onSubmit,
    this.onCancel,
    this.title,
  });

  final String phoneNumber;
  final Future<void> Function(String code) onSubmit;
  final VoidCallback? onCancel;
  final String? title;

  @override
  State<OtpCodeDialog> createState() => _OtpCodeDialogState();
}

class _OtpCodeDialogState extends State<OtpCodeDialog> {
  final _otpKey = GlobalKey<OtpPinInputState>();
  String _code = '';
  bool _loading = false;

  Future<void> _submit([String? fromPin]) async {
    final code = (fromPin ?? _code).trim();
    if (code.length < 6) return;
    setState(() => _loading = true);
    try {
      await widget.onSubmit(code);
      if (mounted) Navigator.of(context).pop(true);
    } catch (_) {
      if (mounted) {
        setState(() => _loading = false);
        _otpKey.currentState?.clear();
        _otpKey.currentState?.requestFocus();
      }
      rethrow;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final onSurface = theme.colorScheme.onSurface;
    final secondaryColor =
        isDark ? AppTheme.darkTextSecondary : AppTheme.grey600;
    final maxW = MediaQuery.sizeOf(context).width * 0.92;

    return AlertDialog(
      backgroundColor: isDark ? AppTheme.darkSurfaceContainer : Colors.white,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16),
      contentPadding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
      title: Text(
        widget.title ?? OtpSmsConfig.senderDisplayName,
        style: GoogleFonts.poppins(
          fontWeight: FontWeight.w700,
          color: onSurface,
        ),
      ),
      content: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxW),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Entrez le code à 6 chiffres envoyé au ${widget.phoneNumber}',
                style: GoogleFonts.poppins(
                  fontSize: 14,
                  color: secondaryColor,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 8),
              const RecaptchaWebHint(),
              const SizedBox(height: 8),
              OtpPinInput(
                key: _otpKey,
                enabled: !_loading,
                onChanged: (v) => _code = v,
                onCompleted: _submit,
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _loading
              ? null
              : () {
                  widget.onCancel?.call();
                  Navigator.of(context).pop(false);
                },
          child: Text(
            'Annuler',
            style: GoogleFonts.poppins(color: secondaryColor),
          ),
        ),
        FilledButton(
          onPressed: _loading ? null : _submit,
          style: FilledButton.styleFrom(
            backgroundColor: AppTheme.primaryBlack,
            foregroundColor: Colors.white,
          ),
          child: _loading
              ? const SizedBox(
                  height: 20,
                  width: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                  ),
                )
              : Text(
                  'Valider',
                  style: GoogleFonts.poppins(fontWeight: FontWeight.w600),
                ),
        ),
      ],
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    );
  }
}
