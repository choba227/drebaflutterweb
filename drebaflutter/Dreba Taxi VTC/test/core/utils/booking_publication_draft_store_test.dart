import 'package:flutter_test/flutter_test.dart';

import 'package:dreba_taxi_vtc/core/models/booking_model.dart';
import 'package:dreba_taxi_vtc/core/utils/booking_publication_draft_store.dart';

void main() {
  tearDown(BookingPublicationDraftStore.clear);

  test('conserve et consomme le brouillon de publication', () {
    final draft = Booking(
      status: 'pending',
      pickupAddress: 'Niamey',
      pickupLocation: const {'lat': 13.5, 'lng': 2.1},
      clientId: '90123456',
      clientPhone: '+22790123456',
    );

    BookingPublicationDraftStore.set(draft);
    expect(BookingPublicationDraftStore.peek(), same(draft));

    final taken = BookingPublicationDraftStore.take();
    expect(taken, same(draft));
    expect(BookingPublicationDraftStore.peek(), isNull);
  });
}
