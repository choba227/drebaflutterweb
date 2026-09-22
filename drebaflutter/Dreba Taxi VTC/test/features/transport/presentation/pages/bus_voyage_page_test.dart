import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:dreba_taxi_vtc/features/transport/domain/bus_schedule.dart';
import 'package:dreba_taxi_vtc/features/transport/presentation/pages/bus_voyage_page.dart';

void main() {
  testWidgets('lists departures and disables a full trip', (tester) async {
    final trips = searchBusTrips(
      fromId: 'niamey',
      toId: 'dosso',
      date: DateTime(2026, 9, 22),
      now: DateTime(2026, 9, 22, 6),
    );
    expect(trips.length, greaterThan(1));

    BusTrip? selected;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: BusTripList(
            trips: trips,
            passengers: 1,
            seatsLeft: {trips.first.id: 0, trips.last.id: 12},
            onSelect: (trip) => selected = trip,
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Salim Transport · 3 h'), findsWidgets);
    expect(find.text('4\u00A0000 F'), findsWidgets);
    expect(find.text('Complet'), findsOneWidget);
    expect(find.text('12 places'), findsOneWidget);

    await tester.tap(find.text('12 places'));
    await tester.pump();
    expect(selected?.id, trips.last.id);
  });
}
