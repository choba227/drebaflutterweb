import 'package:dreba_taxi_vtc/core/widgets/ride_timeline_stepper.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('RideTimelineStepper.activeIndexFor', () {
    test('client pending → recherche', () {
      expect(
        RideTimelineStepper.activeIndexFor(
          variant: RideTimelineVariant.client,
          bookingStatus: 'pending',
        ),
        0,
      );
    });

    test('client accepted driver_approaching → chauffeur', () {
      expect(
        RideTimelineStepper.activeIndexFor(
          variant: RideTimelineVariant.client,
          bookingStatus: 'accepted',
          rideStatus: 'driver_approaching',
        ),
        1,
      );
    });

    test('client en_route → course', () {
      expect(
        RideTimelineStepper.activeIndexFor(
          variant: RideTimelineVariant.client,
          bookingStatus: 'in_progress',
          rideStatus: 'en_route',
        ),
        2,
      );
    });

    test('client arrived_destination → arrivée', () {
      expect(
        RideTimelineStepper.activeIndexFor(
          variant: RideTimelineVariant.client,
          bookingStatus: 'in_progress',
          rideStatus: 'arrived_destination',
        ),
        3,
      );
    });

    test('completed → terminé', () {
      expect(
        RideTimelineStepper.activeIndexFor(
          variant: RideTimelineVariant.client,
          bookingStatus: 'completed',
        ),
        4,
      );
    });

    test('cancelled → masqué', () {
      expect(
        RideTimelineStepper.activeIndexFor(
          variant: RideTimelineVariant.client,
          bookingStatus: 'cancelled',
        ),
        -1,
      );
    });

    test('driver accepted arrived → pickup', () {
      expect(
        RideTimelineStepper.activeIndexFor(
          variant: RideTimelineVariant.driver,
          bookingStatus: 'accepted',
          rideStatus: 'arrived',
        ),
        1,
      );
    });
  });
}
