import 'package:flutter/material.dart';

/// Ancien bandeau d'info reCAPTCHA sur les formulaires (masqué).
/// Le widget réel `#recaptcha-container` reste utilisé pour l'OTP web.
class RecaptchaWebHint extends StatelessWidget {
  const RecaptchaWebHint({super.key});

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}
