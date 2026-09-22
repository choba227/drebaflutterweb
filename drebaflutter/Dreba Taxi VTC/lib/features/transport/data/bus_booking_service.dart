import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../core/services/firestore_service.dart';
import '../domain/bus_schedule.dart';

class BusTripFullException implements Exception {
  @override
  String toString() => 'Ce départ est complet.';
}

class BusTicket {
  const BusTicket({
    required this.bookingId,
    required this.reference,
    required this.totalPrice,
  });

  final String bookingId;
  final String reference;
  final int totalPrice;
}

/// Réservation bus isolée des courses VTC.
/// Le compteur de places est atomique via [FieldValue.increment], sans transaction
/// (incompatible web). Un dépassement est annulé avant d'écrire le billet.
class BusBookingService {
  BusBookingService({FirebaseFirestore? firestore, FirestoreService? auth})
      : _firestore = firestore ?? FirebaseFirestore.instance,
        _auth = auth ?? FirestoreService();

  final FirebaseFirestore _firestore;
  final FirestoreService _auth;

  Future<int> seatsLeft(BusTrip trip) async {
    await _auth.ensureAnonymousAuth();
    final snap =
        await _firestore.collection('busTripInventory').doc(trip.id).get();
    final taken = (snap.data()?['taken'] as num?)?.toInt() ?? 0;
    return seatsRemaining(capacity: trip.capacity, taken: taken);
  }

  Future<Map<String, int>> seatsLeftFor(List<BusTrip> trips) async {
    final out = <String, int>{};
    for (final trip in trips) {
      try {
        out[trip.id] = await seatsLeft(trip);
      } catch (_) {
        out[trip.id] = trip.capacity;
      }
    }
    return out;
  }

  Future<BusTicket> confirm({
    required BusTrip trip,
    required int passengers,
    required String firstName,
    required String lastName,
    required String phone,
    String? clientPhone,
    String? clientId,
  }) async {
    if (passengers < 1 || passengers > 6) {
      throw Exception('Nombre de places invalide.');
    }
    await _auth.ensureAnonymousAuth();
    final inventory =
        _firestore.collection('busTripInventory').doc(trip.id);

    await inventory.set({
      'tripId': trip.id,
      'capacity': trip.capacity,
      'taken': FieldValue.increment(passengers),
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));

    final after = await inventory.get();
    final taken = (after.data()?['taken'] as num?)?.toInt() ?? passengers;
    if (taken > trip.capacity) {
      await inventory.set({
        'taken': FieldValue.increment(-passengers),
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
      throw BusTripFullException();
    }

    final total = trip.totalFor(passengers);
    final doc = await _firestore.collection('busBookings').add({
      'tripId': trip.id,
      'companyId': trip.companyId,
      'companyName': trip.companyName,
      'firstName': firstName.trim(),
      'lastName': lastName.trim(),
      'phone': phone.trim(),
      if (clientPhone != null && clientPhone.isNotEmpty) 'clientPhone': clientPhone,
      if (clientId != null && clientId.isNotEmpty) 'clientId': clientId,
      'departure': trip.fromName,
      'destination': trip.toName,
      'departureAt': trip.departure.toIso8601String(),
      'arrivalAt': trip.arrival.toIso8601String(),
      'passengers': passengers,
      'unitPrice': trip.priceFcfa,
      'totalPrice': total,
      'status': 'confirmed',
      'createdAt': FieldValue.serverTimestamp(),
    });

    final reference = busReferenceFromId(doc.id);
    await doc.update({'reference': reference});
    return BusTicket(
      bookingId: doc.id,
      reference: reference,
      totalPrice: total,
    );
  }
}
