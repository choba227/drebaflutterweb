import '../models/booking_model.dart';
import '../services/firestore_service.dart';

/// Routes client pour le parcours réservation / course.
class BookingNavigationHelper {
  BookingNavigationHelper._();

  static const String waitingDriverPrefix = '/waiting-driver';
  static const String activeRidePrefix = '/active-ride';
  static const String driverSelectionPrefix = '/driver-selection';

  /// Phase pré-pickup (chauffeur en approche ou arrivé).
  static bool isPrePickupPhaseFromStatus(String? rideStatus) {
    final rs = (rideStatus ?? '').trim();
    if (rs.isEmpty) return true;
    return rs == 'driver_approaching' ||
        rs == 'arrived' ||
        rs == 'driver_arrived';
  }

  static bool isPrePickupPhase(Booking booking) {
    return isPrePickupPhaseFromStatus(booking.rideStatus);
  }

  /// Course réellement démarrée (client à bord ou proche destination).
  static bool isInActiveRidePhase(Booking booking) {
    return isInActiveRidePhaseFromStatus(booking.rideStatus);
  }

  static bool isAssignedToDriver(Booking? booking, String? driverId) {
    if (booking == null) return false;
    final assigned = (booking.driverId ?? '').trim();
    final mine = (driverId ?? '').trim();
    if (assigned.isEmpty || mine.isEmpty) return false;
    return assigned == mine;
  }

  static bool isInActiveRidePhaseFromStatus(String? rideStatus) {
    final rs = (rideStatus ?? '').trim();
    return rs == 'en_route' ||
        rs == 'departed' ||
        rs == 'arrived_destination';
  }

  /// Route client selon statut booking (null si terminée / annulée).
  static String? clientRouteForBooking(Booking booking) {
    final id = booking.bookingId;
    if (id == null || id.isEmpty) return null;
    switch (booking.status) {
      case 'pending':
        return '$driverSelectionPrefix/$id';
      case 'accepted':
      case 'in_progress':
        return '$activeRidePrefix/$id';
      default:
        return null;
    }
  }

  static bool isClientRideFlowPath(String path) {
    return path.contains(waitingDriverPrefix) ||
        path.contains(activeRidePrefix) ||
        path.contains(driverSelectionPrefix) ||
        path.contains('/reservation');
  }

  /// Résout la route client à partir de l'ID (lecture Firestore si besoin).
  static Future<String> clientRouteForBookingId(String bookingId) async {
    if (bookingId.trim().isEmpty) {
      return driverSelectionPrefix;
    }
    try {
      final booking = await FirestoreService().getBooking(bookingId);
      if (booking != null) {
        return clientRouteForBooking(booking) ??
            '$waitingDriverPrefix/$bookingId';
      }
    } catch (_) {}
    return '$waitingDriverPrefix/$bookingId';
  }
}
