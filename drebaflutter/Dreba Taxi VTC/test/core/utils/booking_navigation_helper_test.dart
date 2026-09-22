import 'package:dreba_taxi_vtc/core/models/booking_model.dart';
import 'package:dreba_taxi_vtc/core/utils/booking_navigation_helper.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('BookingNavigationHelper P1 unified route', () {
    test('isAssignedToDriver detects reassignment', () {
      final booking = Booking(
        bookingId: 'abc',
        status: 'accepted',
        driverId: 'DRV-2',
        pickupAddress: 'A',
        pickupLocation: const {},
        rideStatus: 'driver_approaching',
      );
      expect(
        BookingNavigationHelper.isAssignedToDriver(booking, 'DRV-2'),
        isTrue,
      );
      expect(
        BookingNavigationHelper.isAssignedToDriver(booking, 'DRV-1'),
        isFalse,
      );
    });
      final route = BookingNavigationHelper.clientRouteForBooking(
        Booking(
          bookingId: 'abc',
          status: 'accepted',
          pickupAddress: 'A',
          pickupLocation: const {},
          rideStatus: 'driver_approaching',
        ),
      );
      expect(route, '/active-ride/abc');
    });

    test('accepted arrived → active-ride', () {
      final route = BookingNavigationHelper.clientRouteForBooking(
        Booking(
          bookingId: 'abc',
          status: 'accepted',
          pickupAddress: 'A',
          pickupLocation: const {},
          rideStatus: 'arrived',
        ),
      );
      expect(route, '/active-ride/abc');
    });

    test('in_progress en_route → active-ride', () {
      final route = BookingNavigationHelper.clientRouteForBooking(
        Booking(
          bookingId: 'abc',
          status: 'in_progress',
          pickupAddress: 'A',
          pickupLocation: const {},
          rideStatus: 'en_route',
        ),
      );
      expect(route, '/active-ride/abc');
    });

    test('isPrePickupPhaseFromStatus', () {
      expect(
        BookingNavigationHelper.isPrePickupPhaseFromStatus('driver_approaching'),
        isTrue,
      );
      expect(
        BookingNavigationHelper.isPrePickupPhaseFromStatus('arrived'),
        isTrue,
      );
      expect(
        BookingNavigationHelper.isPrePickupPhaseFromStatus('en_route'),
        isFalse,
      );
    });
  });
}
