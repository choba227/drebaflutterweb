import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../providers/session_provider.dart';
import '../services/firebase_auth_service.dart';
import '../services/session_service.dart';
import 'auth_navigation_helper.dart';
import '../../features/auth/presentation/widgets/account_link_choice_sheet.dart';

/// Résolution post-OAuth / email quand Firebase est connecté mais sans profil Firestore.
class OAuthAccountResolutionHelper {
  OAuthAccountResolutionHelper._();

  static Future<void> handleUnlinkedClientSession({
    required BuildContext context,
    required FirebaseAuthService auth,
    required String providerLabel,
  }) async {
    final choice = await showAccountLinkChoiceSheet(
      context: context,
      isClient: true,
      providerLabel: providerLabel,
    );
    if (!context.mounted) return;
    if (choice == null) {
      await auth.signOut();
      return;
    }
    if (choice == AccountLinkChoice.linkExisting) {
      await context.push('/link-existing-account?role=client');
      return;
    }
    final client = await auth.createClientFromGoogleUser();
    if (!context.mounted) return;
    await SessionService.setClientSession(
      phoneE164: client.phone == '00000000'
          ? '+22700000000'
          : '+227${client.phone}',
      name: client.fullName,
      clientId: client.clientId,
    );
    notifySessionChanged();
    AuthNavigationHelper.navigateAfterClientLogin(context, client);
  }

  static Future<void> handleUnlinkedDriverSession({
    required BuildContext context,
    required FirebaseAuthService auth,
    required String providerLabel,
  }) async {
    final choice = await showAccountLinkChoiceSheet(
      context: context,
      isClient: false,
      providerLabel: providerLabel,
    );
    if (!context.mounted) return;
    if (choice == null) {
      await auth.signOut();
      return;
    }
    if (choice == AccountLinkChoice.linkExisting) {
      await context.push('/link-existing-account?role=driver');
      return;
    }
    if (context.mounted) {
      context.push('/driver-register');
    }
  }
}
