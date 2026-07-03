import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../core/theme/app_theme.dart';

/// Carte de création de mot de passe / code PIN pour complétion de compte.
class ProfilePasswordSetupCard extends StatelessWidget {
  const ProfilePasswordSetupCard({
    super.key,
    required this.pinController,
    required this.confirmPinController,
    required this.isDriver,
    this.obscurePin = true,
    this.obscureConfirm = true,
    this.onTogglePin,
    this.onToggleConfirm,
  });

  final TextEditingController pinController;
  final TextEditingController confirmPinController;
  final bool isDriver;
  final bool obscurePin;
  final bool obscureConfirm;
  final VoidCallback? onTogglePin;
  final VoidCallback? onToggleConfirm;

  static const Color _ctaColor = Color(0xFFEDAE10);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final borderColor = isDark ? AppTheme.darkBorder : AppTheme.grey300;
    final secondaryColor =
        isDark ? AppTheme.darkTextSecondary : AppTheme.grey600;
    final fillColor = isDark ? AppTheme.darkCard : null;
    final label = isDriver ? 'Code PIN' : 'Mot de passe';

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 20),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _ctaColor.withValues(alpha: isDark ? 0.12 : 0.1),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _ctaColor.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                isDriver ? Icons.local_taxi_rounded : Icons.lock_outline,
                color: _ctaColor,
                size: 22,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Créez votre $label',
                  style: GoogleFonts.poppins(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: theme.colorScheme.onSurface,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            isDriver
                ? 'Choisissez un code PIN à 4–6 chiffres pour vous reconnecter facilement.'
                : 'Choisissez un mot de passe à 4–6 chiffres pour vos prochaines connexions.',
            style: GoogleFonts.poppins(
              fontSize: 12,
              height: 1.4,
              color: secondaryColor,
            ),
          ),
          const SizedBox(height: 16),
          TextFormField(
            controller: pinController,
            decoration: InputDecoration(
              labelText: label,
              fillColor: fillColor,
              filled: fillColor != null,
              prefixIcon: Icon(Icons.lock_outline, color: secondaryColor),
              suffixIcon: onTogglePin != null
                  ? IconButton(
                      icon: Icon(
                        obscurePin
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                        color: secondaryColor,
                      ),
                      onPressed: onTogglePin,
                    )
                  : null,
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
                borderSide: const BorderSide(color: _ctaColor, width: 2),
              ),
            ),
            obscureText: obscurePin,
            keyboardType: TextInputType.number,
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(6),
            ],
            validator: (v) {
              if (v == null || v.isEmpty) return 'Requis';
              if (v.length < 4) return 'Au moins 4 chiffres';
              return null;
            },
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: confirmPinController,
            decoration: InputDecoration(
              labelText: 'Confirmer $label',
              fillColor: fillColor,
              filled: fillColor != null,
              prefixIcon: Icon(Icons.lock_outline, color: secondaryColor),
              suffixIcon: onToggleConfirm != null
                  ? IconButton(
                      icon: Icon(
                        obscureConfirm
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                        color: secondaryColor,
                      ),
                      onPressed: onToggleConfirm,
                    )
                  : null,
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
                borderSide: const BorderSide(color: _ctaColor, width: 2),
              ),
            ),
            obscureText: obscureConfirm,
            keyboardType: TextInputType.number,
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(6),
            ],
            validator: (v) {
              if (v == null || v.isEmpty) return 'Confirmez le $label';
              if (v != pinController.text) return 'Les codes ne correspondent pas';
              return null;
            },
          ),
        ],
      ),
    );
  }
}
