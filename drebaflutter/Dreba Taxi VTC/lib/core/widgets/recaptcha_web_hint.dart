import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Indique à l'utilisateur web de compléter le reCAPTCHA (conteneur `#recaptcha-container`).
class RecaptchaWebHint extends StatelessWidget {
  const RecaptchaWebHint({super.key});

  @override
  Widget build(BuildContext context) {
    if (!kIsWeb) return const SizedBox.shrink();

    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: isDark
            ? const Color(0xFF2A2410)
            : const Color(0xFFFFF8E1),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: const Color(0xFFEDAE10).withValues(alpha: 0.45),
        ),
      ),
      child: Text(
        'Sur le web, une case reCAPTCHA « Je ne suis pas un robot » apparaît '
        'en bas de l\'écran — cochez-la pour recevoir le SMS. '
        'Si rien n\'apparaît, autorisez les pop-ups / scripts Google et vérifiez '
        'le domaine dans Firebase (Domaines autorisés).',
        textAlign: TextAlign.center,
        style: GoogleFonts.poppins(
          fontSize: 12.5,
          height: 1.4,
          color: isDark ? Colors.white70 : const Color(0xFF5C4A00),
        ),
      ),
    );
  }
}
