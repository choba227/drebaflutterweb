import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../models/client_model.dart';
import '../models/driver_model.dart';
import '../services/firebase_auth_service.dart';
import '../../features/auth/presentation/widgets/otp_code_dialog.dart';
import 'auth_error_helper.dart';
import 'mfa_required_exception.dart';

/// Enchaîne Google / email / Apple avec le défi SMS si Firebase exige un 2e facteur.
class MfaSignInHelper {
  MfaSignInHelper._();

  static Future<({Client? client, Driver? driver})?> google(
    BuildContext context,
    FirebaseAuthService auth, {
    String? webRole,
  }) async {
    try {
      return await auth.signInWithGoogle(webRole: webRole);
    } on MfaRequiredException catch (e) {
      return completeChallenge(context, auth, e.resolver);
    }
  }

  static Future<({Client? client, Driver? driver})?> email(
    BuildContext context,
    FirebaseAuthService auth, {
    required String email,
    required String password,
  }) async {
    try {
      return await auth.signInWithEmailPassword(email, password);
    } on MfaRequiredException catch (e) {
      return completeChallenge(context, auth, e.resolver);
    }
  }

  static Future<({Client? client, Driver? driver})?> apple(
    BuildContext context,
    FirebaseAuthService auth,
  ) async {
    try {
      return await auth.signInWithApple();
    } on MfaRequiredException catch (e) {
      return completeChallenge(context, auth, e.resolver);
    }
  }

  static Future<({Client? client, Driver? driver})?> completeChallenge(
    BuildContext context,
    FirebaseAuthService auth,
    MultiFactorResolver resolver,
  ) async {
    late final String verificationId;
    try {
      verificationId = await auth.sendMfaSignInOtp(resolver);
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              AuthErrorHelper.fromException(
                e,
                'Impossible d\'envoyer le code de vérification.',
              ),
            ),
          ),
        );
      }
      return null;
    }
    if (!context.mounted) return null;

    ({Client? client, Driver? driver})? accounts;
    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => OtpCodeDialog(
        phoneNumber: auth.maskedMfaHint(resolver),
        title: 'Confirmez que c\'est bien vous',
        onSubmit: (code) async {
          accounts = await auth.completeMfaSignIn(
            resolver: resolver,
            verificationId: verificationId,
            smsCode: code,
          );
        },
      ),
    );
    if (ok == true) return accounts;
    return null;
  }
}
