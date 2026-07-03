import 'package:flutter/services.dart';

/// Règles communes mot de passe local (téléphone) — chiffres et/ou lettres.
class LocalPasswordHelper {
  LocalPasswordHelper._();

  static const int minLength = 4;
  static const int maxLength = 32;
  static const String fieldLabel = 'Mot de passe';

  static final RegExp _validPassword =
      RegExp(r'^[a-zA-Z0-9_@#$%&*!\-\+]+$');

  static List<TextInputFormatter> inputFormatters({int? maxLen}) => [
        LengthLimitingTextInputFormatter(maxLen ?? maxLength),
        FilteringTextInputFormatter.allow(RegExp(r'[a-zA-Z0-9_@#$%&*!\-\+]')),
      ];

  static String? validate(String? value, {String? label}) {
    final l = label ?? fieldLabel;
    final v = value?.trim() ?? '';
    if (v.isEmpty) return '$l requis';
    if (v.length < minLength) {
      return '$l : au moins $minLength caractères';
    }
    if (v.length > maxLength) {
      return '$l : maximum $maxLength caractères';
    }
    if (!_validPassword.hasMatch(v)) {
      return 'Caractères autorisés : lettres, chiffres et @_#%&*!-+';
    }
    return null;
  }

  static String? validateConfirmation(String? value, String original,
      {String? label}) {
    final l = label ?? fieldLabel;
    final base = validate(value, label: l);
    if (base != null) return base;
    if (value!.trim() != original.trim()) {
      return 'Les mots de passe ne correspondent pas';
    }
    return null;
  }

  static String hintText() =>
      'Lettres et/ou chiffres, $minLength à $maxLength caractères';
}
