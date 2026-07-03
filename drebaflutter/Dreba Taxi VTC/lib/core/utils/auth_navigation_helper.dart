import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../models/client_model.dart';
import '../models/driver_model.dart';
import 'profile_completion_helper.dart';

/// Redirections post-connexion cohérentes (téléphone, email, OTP, social).
class AuthNavigationHelper {
  AuthNavigationHelper._();

  static void navigateAfterClientLogin(BuildContext context, Client? client) {
    if (client != null && ProfileCompletionHelper.isClientAccountReady(client)) {
      context.go('/client-dashboard');
      return;
    }
    if (client != null &&
        !ProfileCompletionHelper.isClientProfileComplete(client)) {
      context.pushReplacement('/client-profile-edit?required=1');
      return;
    }
    if (client != null && !ProfileCompletionHelper.hasClientPassword(client)) {
      context.pushReplacement(
        '/client-profile-edit?required=1&setupPassword=1',
      );
      return;
    }
    context.go('/client-dashboard');
  }

  static void navigateAfterDriverLogin(BuildContext context, Driver? driver) {
    if (driver == null) {
      context.pushReplacement('/driver-dashboard');
      return;
    }
    if (!ProfileCompletionHelper.isDriverProfileComplete(driver)) {
      context.pushReplacement('/driver-profile-edit?required=1');
      return;
    }
    if (!ProfileCompletionHelper.hasDriverPassword(driver)) {
      context.pushReplacement(
        '/driver-profile-edit?required=1&setupPassword=1',
      );
      return;
    }
    if (driver.status == 'approved') {
      context.pushReplacement('/hello/driver');
    } else {
      context.pushReplacement('/driver-dashboard');
    }
  }
}
