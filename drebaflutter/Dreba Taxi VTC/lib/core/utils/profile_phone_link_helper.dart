import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../models/client_model.dart';
import '../models/driver_model.dart';
import '../services/account_identity_service.dart';
import '../services/firebase_auth_service.dart';
import '../services/firestore_service.dart';
import '../theme/app_theme.dart';
import '../utils/auth_error_helper.dart';
import '../utils/local_password_helper.dart';

enum ProfilePhoneLinkOutcome {
  notNeeded,
  cancelled,
  linked,
  blockedOtherAccount,
}

/// Liaison intelligente lors de la complétion de profil OAuth (Google, Apple, email).
class ProfilePhoneLinkHelper {
  ProfilePhoneLinkHelper._();

  static final _identity = AccountIdentityService();

  static bool _isFirebaseUid(String id, User user) => id == user.uid;

  static bool _isClientPlaceholder(Client client) {
    return client.phone == '00000000' ||
        (client.pinHash.trim().isEmpty && client.phone == '00000000');
  }

  static Future<ProfilePhoneLinkOutcome> resolveClientPhoneConflict({
    required BuildContext context,
    required String currentClientId,
    required Client existingClient,
    required String phone8,
    required Future<void> Function(String linkedClientId) onLinked,
  }) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return ProfilePhoneLinkOutcome.notNeeded;

    final existingUid = existingClient.firebaseUid?.trim();
    if (existingUid != null &&
        existingUid.isNotEmpty &&
        existingUid != user.uid) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Ce numéro est déjà lié à un autre compte. '
              'Connectez-vous avec votre mot de passe ou contactez le service client.',
            ),
            backgroundColor: AppTheme.errorRed,
          ),
        );
      }
      return ProfilePhoneLinkOutcome.blockedOtherAccount;
    }

    // Déjà lié au même compte Google / email : conserver le numéro sans redemander le mot de passe.
    if (existingUid == user.uid) {
      await onLinked(existingClient.clientId);
      return ProfilePhoneLinkOutcome.linked;
    }

    final currentClient = await FirestoreService().getClient(currentClientId);
    final isPlaceholder = currentClient != null
        ? _isClientPlaceholder(currentClient) ||
            _identity.isPlaceholderOAuthClientDoc({
              'phone': currentClient.phone,
              'phoneVerified': false,
              'pinHash': currentClient.pinHash,
              'accountStatus': '',
            })
        : _isFirebaseUid(currentClientId, user);

    if (!isPlaceholder && currentClientId == existingClient.clientId) {
      return ProfilePhoneLinkOutcome.notNeeded;
    }
    if (!isPlaceholder && currentClientId.length == 8) {
      return ProfilePhoneLinkOutcome.notNeeded;
    }

    final password = await _showPasswordSheet(
      context: context,
      phone8: phone8,
      roleLabel: 'client',
    );
    if (password == null) return ProfilePhoneLinkOutcome.cancelled;

    try {
      final auth = FirebaseAuthService();
      final linked = await auth.linkFirebaseUserToClient(phone8, password);
      await onLinked(linked.clientId);
      return ProfilePhoneLinkOutcome.linked;
    } catch (e) {
      if (context.mounted) {
        var msg = e.toString().replaceFirst('Exception: ', '');
        msg = AuthErrorHelper.userFriendlyAuthError(msg);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(msg), backgroundColor: AppTheme.errorRed),
        );
      }
      return ProfilePhoneLinkOutcome.cancelled;
    }
  }

  static Future<ProfilePhoneLinkOutcome> resolveDriverPhoneConflict({
    required BuildContext context,
    required String currentDriverId,
    required Driver existingDriver,
    required String phone8,
    required Future<void> Function(String linkedDriverId) onLinked,
  }) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return ProfilePhoneLinkOutcome.notNeeded;

    final existingUid = existingDriver.firebaseUid?.trim();
    if (existingUid != null &&
        existingUid.isNotEmpty &&
        existingUid != user.uid) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Ce numéro est déjà lié à un autre compte chauffeur. '
              'Connectez-vous avec votre mot de passe ou contactez le service client.',
            ),
            backgroundColor: AppTheme.errorRed,
          ),
        );
      }
      return ProfilePhoneLinkOutcome.blockedOtherAccount;
    }

    if (existingUid == user.uid) {
      await onLinked(existingDriver.driverId);
      return ProfilePhoneLinkOutcome.linked;
    }

    final isPlaceholder = _isFirebaseUid(currentDriverId, user);

    if (!isPlaceholder && currentDriverId == existingDriver.driverId) {
      return ProfilePhoneLinkOutcome.notNeeded;
    }
    if (!isPlaceholder) {
      return ProfilePhoneLinkOutcome.notNeeded;
    }

    final password = await _showPasswordSheet(
      context: context,
      phone8: phone8,
      roleLabel: 'chauffeur',
    );
    if (password == null) return ProfilePhoneLinkOutcome.cancelled;

    try {
      final auth = FirebaseAuthService();
      final linked = await auth.linkFirebaseUserToDriver(phone8, password);
      await onLinked(linked.driverId);
      return ProfilePhoneLinkOutcome.linked;
    } catch (e) {
      if (context.mounted) {
        var msg = e.toString().replaceFirst('Exception: ', '');
        msg = AuthErrorHelper.userFriendlyAuthError(msg);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(msg), backgroundColor: AppTheme.errorRed),
        );
      }
      return ProfilePhoneLinkOutcome.cancelled;
    }
  }

  static Future<String?> _showPasswordSheet({
    required BuildContext context,
    required String phone8,
    required String roleLabel,
  }) async {
    final passwordController = TextEditingController();
    var obscure = true;

    return showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        final theme = Theme.of(ctx);
        final isDark = theme.brightness == Brightness.dark;
        final secondary =
            isDark ? AppTheme.darkTextSecondary : AppTheme.grey600;
        final bottomInset = MediaQuery.viewInsetsOf(ctx).bottom;

        return Padding(
          padding: EdgeInsets.fromLTRB(24, 20, 24, 24 + bottomInset),
          child: StatefulBuilder(
            builder: (context, setLocal) {
              return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: AppTheme.grey300,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  Icon(Icons.link_rounded,
                      size: 48, color: AppTheme.primaryGreen),
                  const SizedBox(height: 12),
                  Text(
                    'Compte existant détecté',
                    style: GoogleFonts.poppins(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Le numéro +227 $phone8 est déjà enregistré. '
                    'Entrez votre mot de passe Dreba pour associer votre connexion '
                    'à ce compte $roleLabel.',
                    style: GoogleFonts.poppins(
                      fontSize: 14,
                      height: 1.45,
                      color: secondary,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 20),
                  TextField(
                    controller: passwordController,
                    obscureText: obscure,
                    decoration: InputDecoration(
                      labelText: LocalPasswordHelper.fieldLabel,
                      hintText: LocalPasswordHelper.hintText(),
                      prefixIcon: Icon(Icons.lock_outline, color: secondary),
                      suffixIcon: IconButton(
                        icon: Icon(
                          obscure
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined,
                          color: secondary,
                        ),
                        onPressed: () =>
                            setLocal(() => obscure = !obscure),
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    inputFormatters: LocalPasswordHelper.inputFormatters(),
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    height: 50,
                    child: FilledButton(
                      onPressed: () {
                        final validation =
                            LocalPasswordHelper.validate(
                                passwordController.text.trim());
                        if (validation != null) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text(validation)),
                          );
                          return;
                        }
                        Navigator.pop(ctx, passwordController.text);
                      },
                      style: FilledButton.styleFrom(
                        backgroundColor: AppTheme.primaryGreen,
                      ),
                      child: Text(
                        'Associer mon compte',
                        style: GoogleFonts.poppins(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: Text(
                      'Utiliser un autre numéro',
                      style: GoogleFonts.poppins(color: secondary),
                    ),
                  ),
                ],
              );
            },
          ),
        );
      },
    );
  }
}
