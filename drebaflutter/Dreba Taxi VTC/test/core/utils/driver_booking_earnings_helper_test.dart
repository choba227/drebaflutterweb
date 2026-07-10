import 'package:flutter_test/flutter_test.dart';
import 'package:dreba_taxi_vtc/core/models/booking_model.dart';
import 'package:dreba_taxi_vtc/core/utils/driver_booking_earnings_helper.dart';

Booking _completedBooking(DateTime date, {double price = 1000}) {
  return Booking(
    bookingId: 'b-${date.millisecondsSinceEpoch}',
    status: 'completed',
    pickupAddress: 'Pickup test',
    pickupLocation: const {'lat': 13.5, 'lng': 2.1},
    finalPrice: price,
    updatedAt: date,
  );
}

Booking _cancelledBooking(DateTime date) {
  return Booking(
    bookingId: 'c-${date.millisecondsSinceEpoch}',
    status: 'cancelled',
    pickupAddress: 'Pickup cancelled',
    pickupLocation: const {'lat': 13.5, 'lng': 2.1},
    updatedAt: date,
  );
}

void main() {
  group('DriverBookingEarningsHelper period', () {
    test('today filter keeps only same-day completed rides', () {
      final now = DateTime.now();
      final yesterday = now.subtract(const Duration(days: 1));
      final bookings = [
        _completedBooking(now, price: 500),
        _completedBooking(yesterday, price: 900),
      ];

      final total = DriverBookingEarningsHelper.sumNetEarningsForPeriod(
        bookings,
        DriverEarningsPeriod.today,
      );

      expect(total, greaterThan(0));
      expect(total, lessThan(500 + 900));
    });

    test('period filter includes cancelled rides for activity stats', () {
      final now = DateTime.now();
      final cancelled = _cancelledBooking(now);
      final completed = _completedBooking(now, price: 800);

      expect(
        DriverBookingEarningsHelper.isInPeriod(
          cancelled,
          DriverEarningsPeriod.today,
        ),
        isTrue,
      );
      expect(
        DriverBookingEarningsHelper.isInPeriod(
          completed,
          DriverEarningsPeriod.today,
        ),
        isTrue,
      );

      final net = DriverBookingEarningsHelper.sumNetEarningsForPeriod(
        [cancelled, completed],
        DriverEarningsPeriod.today,
      );
      expect(net, greaterThan(0));
      expect(net, lessThanOrEqualTo(800));
    });

    test('periodLabel returns French labels', () {
      expect(
        DriverBookingEarningsHelper.periodLabel(DriverEarningsPeriod.today),
        "Aujourd'hui",
      );
      expect(
        DriverBookingEarningsHelper.periodLabel(DriverEarningsPeriod.all),
        'Total',
      );
      expect(
        DriverBookingEarningsHelper.periodLabel(DriverEarningsPeriod.week),
        'Cette semaine',
      );
    });
  });
}
