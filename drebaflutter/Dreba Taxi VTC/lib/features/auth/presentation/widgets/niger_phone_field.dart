import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/responsive_helper.dart';

/// Formate 8 chiffres locaux en « 96 12 34 56 ».
class NigerPhoneLocalFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final digits = newValue.text.replaceAll(RegExp(r'\D'), '');
    final limited = digits.length > 8 ? digits.substring(0, 8) : digits;
    final buffer = StringBuffer();
    for (var i = 0; i < limited.length; i++) {
      if (i > 0 && i % 2 == 0) buffer.write(' ');
      buffer.write(limited[i]);
    }
    final formatted = buffer.toString();
    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: formatted.length),
    );
  }
}

/// Champ téléphone Niger (+227) — responsive, sans overflow sur petits écrans.
class NigerPhoneField extends StatelessWidget {
  const NigerPhoneField({
    super.key,
    required this.controller,
    this.enabled = true,
    this.validator,
    this.onChanged,
    this.autofocus = false,
    this.focusNode,
  });

  final TextEditingController controller;
  final bool enabled;
  final String? Function(String?)? validator;
  final ValueChanged<String>? onChanged;
  final bool autofocus;
  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final compact = ResponsiveHelper.isVerySmallScreen(context);
    final borderColor = isDark ? AppTheme.darkBorder : AppTheme.grey300;
    final fieldBg = isDark ? AppTheme.darkCard : Colors.white;
    final pickerBg = isDark ? AppTheme.darkSurfaceContainer : AppTheme.grey100;
    final fontSize = compact ? 14.0 : 16.0;
    final pickerWidth = compact ? 68.0 : 80.0;

    return TextFormField(
      controller: controller,
      focusNode: focusNode,
      enabled: enabled,
      autofocus: autofocus,
      onChanged: onChanged,
      validator: validator,
      style: GoogleFonts.poppins(
        fontSize: fontSize,
        fontWeight: FontWeight.w500,
        color: theme.colorScheme.onSurface,
      ),
      decoration: InputDecoration(
        hintText: '96 12 34 56',
        hintStyle: GoogleFonts.poppins(
          fontSize: fontSize,
          color: isDark ? AppTheme.darkTextTertiary : AppTheme.grey400,
        ),
        filled: true,
        fillColor: fieldBg,
        isDense: true,
        contentPadding: EdgeInsets.symmetric(
          vertical: compact ? 14 : 16,
          horizontal: 8,
        ),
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
          borderSide: const BorderSide(color: AppTheme.accentGold, width: 2),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppTheme.errorRed),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppTheme.errorRed, width: 2),
        ),
        errorMaxLines: 2,
        prefixIcon: Padding(
          padding: EdgeInsets.only(left: compact ? 2 : 4),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: pickerWidth,
                height: compact ? 44 : 48,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: pickerBg,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('🇳🇪', style: TextStyle(fontSize: compact ? 18 : 20)),
                    Icon(
                      Icons.keyboard_arrow_down_rounded,
                      size: compact ? 18 : 20,
                      color: isDark
                          ? AppTheme.darkTextTertiary
                          : AppTheme.grey600,
                    ),
                  ],
                ),
              ),
              Container(
                width: 1,
                height: compact ? 28 : 32,
                margin: const EdgeInsets.symmetric(horizontal: 8),
                color: borderColor,
              ),
              Text(
                '+227',
                style: GoogleFonts.poppins(
                  fontSize: fontSize,
                  fontWeight: FontWeight.w500,
                  color: theme.colorScheme.onSurface,
                ),
              ),
              const SizedBox(width: 4),
            ],
          ),
        ),
        prefixIconConstraints: BoxConstraints(
          minWidth: compact ? 148 : 168,
          minHeight: compact ? 48 : 56,
        ),
      ),
      keyboardType: TextInputType.phone,
      textInputAction: TextInputAction.done,
      inputFormatters: [
        FilteringTextInputFormatter.digitsOnly,
        NigerPhoneLocalFormatter(),
      ],
    );
  }
}
