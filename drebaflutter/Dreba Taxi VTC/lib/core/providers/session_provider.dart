import 'package:flutter/foundation.dart';

/// Notifier global pour rafraîchir le routeur quand la session change.
/// Utilisé par GoRouter.refreshListenable pour re-exécuter les redirects.
final sessionRefreshNotifier = ValueNotifier<int>(0);

/// Appeler après login ou logout pour que le routeur re-évalue les redirects.
void notifySessionChanged() {
  sessionRefreshNotifier.value++;
}

/// État de session pour Riverpod (client ou chauffeur connecté).
class SessionState {
  const SessionState({
    this.clientPhone,
    this.driverId,
  });

  final String? clientPhone;
  final String? driverId;

  bool get isClientLoggedIn => clientPhone != null && clientPhone!.isNotEmpty;
  bool get isDriverLoggedIn => driverId != null && driverId!.isNotEmpty;
  bool get isLoggedIn => isClientLoggedIn || isDriverLoggedIn;

  SessionState copyWith({String? clientPhone, String? driverId}) {
    return SessionState(
      clientPhone: clientPhone ?? this.clientPhone,
      driverId: driverId ?? this.driverId,
    );
  }
}
