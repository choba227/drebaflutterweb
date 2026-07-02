import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../../core/config/otp_sms_config.dart';
import '../../../../core/theme/app_theme.dart';

/// Dialog pour saisir le code SMS reçu (Phone Auth).
class OtpCodeDialog extends StatefulWidget {
  const OtpCodeDialog({
    super.key,
    required this.phoneNumber,
    required this.onSubmit,
    this.onCancel,
  });

  final String phoneNumber;
  final Future<void> Function(String code) onSubmit;
  final VoidCallback? onCancel;

  @override
  State<OtpCodeDialog> createState() => _OtpCodeDialogState();
}

class _OtpCodeDialogState extends State<OtpCodeDialog> {
  final _controller = TextEditingController();
  bool _loading = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final code = _controller.text.trim();
    if (code.length < 4) return;
    setState(() => _loading = true);
    try {
      await widget.onSubmit(code);
      if (mounted) Navigator.of(context).pop(true);
    } catch (_) {
      if (mounted) setState(() => _loading = false);
      rethrow;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final onSurface = theme.colorScheme.onSurface;
    final secondaryColor = isDark ? AppTheme.darkTextSecondary : AppTheme.grey600;
    final borderColor = isDark ? AppTheme.darkBorder : AppTheme.grey300;
    final fillColor = isDark ? AppTheme.darkCard : null;
    final maxW = MediaQuery.sizeOf(context).width * 0.9;

    return AlertDialog(
      backgroundColor: isDark ? AppTheme.darkSurfaceContainer : null,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16),
      contentPadding: const EdgeInsets.fromLTRB(24, 12, 24, 16),
      title: Text(
        OtpSmsConfig.senderDisplayName,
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
                'Code de vérification',
                style: GoogleFonts.poppins(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: onSurface,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Entrez le code à 6 chiffres envoyé par ${OtpSmsConfig.senderDisplayName} '
                'au ${widget.phoneNumber}',
                style: GoogleFonts.poppins(
                  fontSize: 14,
                  color: secondaryColor,
                ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _controller,
                keyboardType: TextInputType.number,
                maxLength: 6,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: InputDecoration(
                  hintText: '123456',
                  counterText: '',
                  fillColor: fillColor,
                  filled: isDark,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: borderColor),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: borderColor),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(
                      color: AppTheme.accentGold,
                      width: 2,
                    ),
                  ),
                ),
                style: GoogleFonts.poppins(
                  fontSize: 18,
                  letterSpacing: 4,
                  color: onSurface,
                ),
                onSubmitted: (_) => _submit(),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _loading ? null : () => Navigator.of(context).pop(false),
          child: Text(
            'Annuler',
            style: GoogleFonts.poppins(color: secondaryColor),
          ),
        ),
        FilledButton(
          onPressed: _loading ? null : _submit,
          style: FilledButton.styleFrom(
            backgroundColor: AppTheme.accentGold,
            foregroundColor: isDark ? Colors.white : AppTheme.primaryBlack,
          ),
          child: _loading
              ? SizedBox(
                  height: 20,
                  width: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    valueColor: AlwaysStoppedAnimation<Color>(
                      isDark ? Colors.white : AppTheme.primaryBlack,
                    ),
                  ),
                )
              : Text(
                  'Valider',
                  style: GoogleFonts.poppins(fontWeight: FontWeight.w600),
                ),
        ),
      ],
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    );
  }
}
