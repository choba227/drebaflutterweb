import 'package:flutter_test/flutter_test.dart';
import 'package:dreba_taxi_vtc/features/transport/domain/bus_schedule.dart';

void main() {
  test('Niamey to Zinder lists automatic departures and skips past ones', () {
    final day = DateTime(2026, 9, 22);
    final trips = searchBusTrips(
      fromId: 'niamey',
      toId: 'zinder',
      date: day,
      now: DateTime(2026, 9, 22, 8),
    );

    expect(trips.map((t) => t.companyName), ['Nizar Transport']);
    expect(trips.single.priceFcfa, 16500);
    expect(trips.single.departure.hour, 20);
    expect(trips.single.arrivesNextDay, isTrue);
    expect(trips.single.totalFor(2), 33000);
    expect(trips.single.id, contains('niamey_zinder_20260922'));
  });

  test('return legs and same-city searches stay independent', () {
    final day = DateTime(2026, 9, 23);
    final back = searchBusTrips(
      fromId: 'zinder',
      toId: 'niamey',
      date: day,
      now: DateTime(2026, 9, 23, 4),
    );
    expect(back, isNotEmpty);
    expect(back.every((t) => t.fromId == 'zinder' && t.toId == 'niamey'), isTrue);

    expect(
      searchBusTrips(
        fromId: 'niamey',
        toId: 'niamey',
        date: day,
        now: DateTime(2026, 9, 23, 4),
      ),
      isEmpty,
    );
    expect(
      searchBusTrips(
        fromId: 'niamey',
        toId: 'dosso',
        date: DateTime(2026, 9, 21),
        now: DateTime(2026, 9, 22, 10),
      ),
      isEmpty,
    );
  });

  test('price, reference and remaining seats', () {
    expect(formatBusPrice(18000), '18\u00A0000 F');
    expect(formatBusDuration(840), '14 h');
    expect(busReferenceFromId('abc123xyz'), 'DRB-123XYZ');
    expect(busStatusLabel('confirmed'), 'Confirmé');
    expect(seatsRemaining(capacity: 49, taken: 47), 2);
    expect(seatsRemaining(capacity: 49, taken: 60), 0);
  });
}
