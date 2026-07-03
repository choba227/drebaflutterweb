import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../services/firestore_service.dart';
import '../services/session_service.dart';
import 'session_provider.dart';

/// Providers Riverpod pour une gestion d'état optimisée.
/// Réduit les rebuilds inutiles et améliore la fluidité.
/// Utiliser ref.watch() pour des mises à jour ciblées (pas tout l'arbre UI).

/// FirestoreService - singleton partagé (évite les instanciations multiples).
final firestoreProvider = Provider<FirestoreService>((ref) => FirestoreService());

/// Session client - écoute asynchrone, rebuild ciblé uniquement quand la session change.
final clientSessionProvider = FutureProvider<String?>((ref) async {
  return SessionService.getClientPhoneE164();
});

/// Session chauffeur - idem.
final driverSessionProvider = FutureProvider<String?>((ref) async {
  return SessionService.getDriverId();
});

/// État de session combiné - utile pour les écrans qui doivent réagir aux deux types.
final sessionStateProvider = FutureProvider<SessionState>((ref) async {
  final client = await SessionService.getClientPhoneE164();
  final driver = await SessionService.getDriverId();
  return SessionState(clientPhone: client, driverId: driver);
});

/// Données affichées dans la bulle de minimisation (course en attente / en cours).
class MinimizedBookingData {
  final String bookingId;
  final String? status;
  final String? rideStatus;

  const MinimizedBookingData({
    required this.bookingId,
    this.status,
    this.rideStatus,
  });
}

/// Bulle de minimisation : affichée quand le client quitte la page publication/suivi.
/// Redirige vers la nouvelle salle d'attente (driver-selection) ou la page course en cours (active-ride).
class MinimizedBookingBubbleNotifier extends Notifier<MinimizedBookingData?> {
  @override
  MinimizedBookingData? build() => null;

  void set(String? bookingId, [String? status, String? rideStatus]) {
    state = bookingId != null
        ? MinimizedBookingData(
            bookingId: bookingId,
            status: status,
            rideStatus: rideStatus,
          )
        : null;
  }
}

final minimizedBookingBubbleProvider =
    NotifierProvider<MinimizedBookingBubbleNotifier, MinimizedBookingData?>(
  MinimizedBookingBubbleNotifier.new,
);

/// Bulle chauffeur : course active en cours (redirige vers driver-active-ride).
class DriverActiveRideBubbleNotifier extends Notifier<String?> {
  @override
  String? build() => null;

  void set(String? bookingId) {
    state = bookingId;
  }
}

final driverActiveRideBubbleProvider =
    NotifierProvider<DriverActiveRideBubbleNotifier, String?>(
  DriverActiveRideBubbleNotifier.new,
);
