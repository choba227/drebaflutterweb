import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/responsive_helper.dart';
import '../../../../core/widgets/recaptcha_web_hint.dart';

/// Écran code SMS — typographie et hiérarchie type Uber.
class UberOtpScaffold extends StatelessWidget {
  const UberOtpScaffold({
    super.key,
    required this.title,
    required this.maskedPhone,
    required this.otpSlot,
    required this.resendSlot,
    this.onBack,
    this.errorText,
    this.isBusy = false,
    this.busyLabel = 'Vérification…',
  });

  final String title;
  final String maskedPhone;
  final Widget otpSlot;
  final Widget resendSlot;
  final VoidCallback? onBack;
  final String? errorText;
  final bool isBusy;
  final String busyLabel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final onSurface = theme.colorScheme.onSurface;
    final secondary =
        isDark ? AppTheme.darkTextSecondary : const Color(0xFF5E5E5E);
    final hp = ResponsiveHelper.horizontalPadding(context);
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return Scaffold(
      resizeToAvoidBottomInset: true,
      backgroundColor: isDark ? theme.scaffoldBackgroundColor : Colors.white,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(8, 4, hp, 0),
              child: Align(
                alignment: Alignment.centerLeft,
                child: IconButton(
                  onPressed: onBack,
                  icon: Icon(Icons.arrow_back, color: onSurface),
                ),
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(hp, 8, hp, 24 + bottomInset),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 440),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: GoogleFonts.poppins(
                          fontSize: 28,
                          fontWeight: FontWeight.w700,
                          height: 1.15,
                          letterSpacing: -0.6,
                          color: onSurface,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        'Saisissez le code à 6 chiffres envoyé au $maskedPhone',
                        style: GoogleFonts.poppins(
                          fontSize: 15,
                          height: 1.45,
                          color: secondary,
                        ),
                      ),
                      const SizedBox(height: 28),
                      const RecaptchaWebHint(),
                      otpSlot,
                      if (errorText != null) ...[
                        const SizedBox(height: 14),
                        Text(
                          errorText!,
                          style: GoogleFonts.poppins(
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                            color: AppTheme.errorRed,
                          ),
                        ),
                      ],
                      const SizedBox(height: 22),
                      if (isBusy)
                        Row(
                          children: [
                            const SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(strokeWidth: 2.2),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                busyLabel,
                                style: GoogleFonts.poppins(
                                  fontSize: 14,
                                  color: secondary,
                                ),
                              ),
                            ),
                          ],
                        )
                      else
                        resendSlot,
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
