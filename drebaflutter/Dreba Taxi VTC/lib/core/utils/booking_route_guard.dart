import '../models/booking_model.dart';
import '../services/firestore_service.dart';
import '../services/session_service.dart';
import 'booking_navigation_helper.dart';
import 'web_entry_route.dart';

/// Vérifications d'accès et cohérence des routes **course** (client / chauffeur).
///
/// Ne jamais rediriger les routes publiques (login, splash, onboarding) :
/// filtrer d'abord par préfixe de parcours course, puis vérifier [bookingId].
/// Régression connue : un `return` sur `bookingId == null` sans ce filtre
/// renvoyait toute l'app vers le splash.
class BookingRouteGuard {
  BookingRouteGuard._();

  static final _firestore = FirestoreService();

  static String _clientDashboardHomeResetRoute() {
    final reset = DateTime.now().millisecondsSinceEpoch;
    return '/client-dashboard?tab=0&reset=$reset';
  }

  /// Redirect si la route course est invalide (session, propriété, statut).
  /// Retourne `null` si l'accès est autorisé.
  static Future<String?> redirectForRidePath({
    required String path,
    required Map<String, String> pathParameters,
  }) async {
    final isClientWaiting = path.startsWith(
      BookingNavigationHelper.waitingDriverPrefix,
    );
    final isClientActive = path.startsWith(
      BookingNavigationHelper.activeRidePrefix,
    );
    final isClientSelection = path.startsWith(
      BookingNavigationHelper.driverSelectionPrefix,
    );
    final isDriverActive = path.contains('/driver-active-ride');
    final isPublicTrack = path.startsWith('/track-ride/');

    // Routes hors parcours course : ne pas intercepter (login, onboarding, etc.).
    if (!isClientWaiting &&
        !isClientActive &&
        !isClientSelection &&
        !isDriverActive &&
        !isPublicTrack) {
      return null;
    }

    if (isPublicTrack) return null;

    // Brouillon publication (/driver-selection sans ID, extra: Booking).
    if (isClientSelection &&
        (path == '/driver-selection' || path.endsWith('/driver-selection'))) {
      return null;
    }

    final bookingId = pathParameters['bookingId']?.trim();
    if (bookingId == null || bookingId.isEmpty) {
      return publicEntryRoute();
    }

    Booking? booking;
    try {
      booking = await _firestore.getBooking(bookingId);
    } catch (_) {
      booking = null;
    }

    if (isDriverActive) {
      final driverId = await SessionService.getDriverId();
      if (driverId == null || driverId.isEmpty) return publicEntryRoute();
      if (booking == null) return '/driver-dashboard';
      return _redirectForDriverRide(booking, driverId);
    }

    final hasClient = await SessionService.hasClientSession();
    if (!hasClient) return publicEntryRoute();
    if (booking == null) return _clientDashboardHomeResetRoute();
    return _redirectForClientRide(booking, path);
  }

  static String? _redirectForDriverRide(
    Booking booking,
    String sessionDriverId,
  ) {
    if (booking.status == 'completed' || booking.status == 'cancelled') {
      return '/driver-dashboard?tab=3';
    }
    if (booking.status != 'accepted' && booking.status != 'in_progress') {
      return '/driver-dashboard?tab=1';
    }
    final assigned = booking.driverId?.trim() ?? '';
    if (assigned.isNotEmpty && assigned != sessionDriverId) {
      return '/driver-dashboard';
    }
    return null;
  }

  static Future<String?> _redirectForClientRide(
    Booking booking,
    String path,
  ) async {
    final clientPhone = await SessionService.getClientPhoneE164();
    final clientId = await SessionService.getClientId();
    if (!_clientOwnsBooking(booking, clientPhone, clientId)) {
      return _clientDashboardHomeResetRoute();
    }

    if (booking.status == 'completed' || booking.status == 'cancelled') {
      return _clientDashboardHomeResetRoute();
    }

    final expected = BookingNavigationHelper.clientRouteForBooking(booking);
    if (expected == null) {
      return _clientDashboardHomeResetRoute();
    }

    final expectedPath = expected.split('?').first;
    if (!path.startsWith(expectedPath)) {
      return expected;
    }
    return null;
  }

  static bool clientOwnsBooking(
    Booking booking,
    String? clientPhoneE164,
    String? clientId,
  ) => _clientOwnsBooking(booking, clientPhoneE164, clientId);

  static bool _clientOwnsBooking(
    Booking booking,
    String? clientPhoneE164,
    String? clientId,
  ) {
    if (booking.isPaidForSomeoneElse == true) {
      final payerPhone = booking.payerPhone?.trim();
      if (payerPhone != null &&
          payerPhone.isNotEmpty &&
          clientPhoneE164 != null &&
          _phonesMatch(payerPhone, clientPhoneE164)) {
        return true;
      }
    }
    final bookingPhone = booking.clientPhone?.trim();
    if (bookingPhone != null &&
        bookingPhone.isNotEmpty &&
        clientPhoneE164 != null &&
        _phonesMatch(bookingPhone, clientPhoneE164)) {
      return true;
    }
    final bid = booking.clientId?.trim();
    if (bid != null && bid.isNotEmpty && clientId != null && clientId == bid) {
      return true;
    }
    return false;
  }

  static bool _phonesMatch(String a, String b) {
    final da = a.replaceAll(RegExp(r'\D'), '');
    final db = b.replaceAll(RegExp(r'\D'), '');
    if (da.isEmpty || db.isEmpty) return false;
    final na = da.length >= 8 ? da.substring(da.length - 8) : da;
    final nb = db.length >= 8 ? db.substring(db.length - 8) : db;
    return na == nb;
  }

  static Booking? pickMostRecentActive(Iterable<Booking> bookings) {
    final list = bookings.toList();
    if (list.isEmpty) return null;
    list.sort((a, b) {
      final aPri = a.status == 'in_progress'
          ? 0
          : a.status == 'accepted'
          ? 1
          : 2;
      final bPri = b.status == 'in_progress'
          ? 0
          : b.status == 'accepted'
          ? 1
          : 2;
      final pri = aPri.compareTo(bPri);
      if (pri != 0) return pri;
      final ad =
          a.updatedAt ?? a.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0);
      final bd =
          b.updatedAt ?? b.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0);
      return bd.compareTo(ad);
    });
    return list.first;
  }
}
