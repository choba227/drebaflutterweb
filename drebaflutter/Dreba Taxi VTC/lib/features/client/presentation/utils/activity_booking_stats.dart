import '../../../../core/models/booking_model.dart';

/// Compteurs de l’onglet Activité — toujours calculés sur toute la liste,
/// jamais sur le sous-ensemble déjà filtré.
class ActivityBookingStats {
  const ActivityBookingStats({
    required this.total,
    required this.past,
    required this.completed,
    required this.cancelled,
  });

  /// Toutes les courses (actives + passées).
  final int total;

  /// Courses passées (terminées + annulées).
  final int past;

  final int completed;
  final int cancelled;

  static bool isPastStatus(String status) {
    final s = status.toLowerCase();
    return s == 'completed' || s == 'cancelled';
  }

  factory ActivityBookingStats.from(Iterable<Booking> bookings) {
    var completed = 0;
    var cancelled = 0;
    var total = 0;
    for (final b in bookings) {
      total++;
      final s = b.status.toLowerCase();
      if (s == 'completed') {
        completed++;
      } else if (s == 'cancelled') {
        cancelled++;
      }
    }
    return ActivityBookingStats(
      total: total,
      past: completed + cancelled,
      completed: completed,
      cancelled: cancelled,
    );
  }

  /// Historique affiché : courses passées, éventuellement filtrées.
  static List<Booking> pastBookings(
    Iterable<Booking> bookings, {
    String filter = 'all',
  }) {
    final normalized = filter.toLowerCase();
    return bookings.where((b) {
      final s = b.status.toLowerCase();
      if (!isPastStatus(s)) return false;
      if (normalized == 'all' || normalized == 'total') return true;
      return s == normalized;
    }).toList();
  }
}
