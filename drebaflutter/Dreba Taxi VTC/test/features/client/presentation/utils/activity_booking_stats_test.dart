import 'package:flutter_test/flutter_test.dart';
import 'package:dreba_taxi_vtc/core/models/booking_model.dart';
import 'package:dreba_taxi_vtc/features/client/presentation/utils/activity_booking_stats.dart';

Booking _b(String status, {String? id}) {
  return Booking(
    bookingId: id ?? status,
    status: status,
    pickupAddress: 'Niamey',
    pickupLocation: const {'latitude': 13.5, 'longitude': 2.1},
  );
}

void main() {
  test('counts stay stable and ignore the active filter subset', () {
    final bookings = [
      _b('completed', id: 'c1'),
      _b('completed', id: 'c2'),
      _b('cancelled', id: 'x1'),
      _b('pending', id: 'p1'),
      _b('in_progress', id: 'i1'),
    ];

    final stats = ActivityBookingStats.from(bookings);
    expect(stats.total, 5);
    expect(stats.past, 3);
    expect(stats.completed, 2);
    expect(stats.cancelled, 1);

    expect(ActivityBookingStats.pastBookings(bookings).length, 3);
    expect(
      ActivityBookingStats.pastBookings(bookings, filter: 'completed').length,
      2,
    );
    expect(
      ActivityBookingStats.pastBookings(bookings, filter: 'cancelled').length,
      1,
    );
  });

  test('cancelled without a driver still counts', () {
    final bookings = [_b('cancelled', id: 'no-driver')];
    final stats = ActivityBookingStats.from(bookings);
    expect(stats.cancelled, 1);
    expect(stats.past, 1);
    expect(ActivityBookingStats.pastBookings(bookings).length, 1);
  });
}
