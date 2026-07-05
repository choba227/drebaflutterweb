import 'dart:convert';

import 'package:intl/intl.dart';

import '../models/booking_model.dart';
import '../models/client_model.dart';
import '../models/driver_model.dart';
import '../utils/share_export_helper.dart';

/// Export CSV admin (réservations, chauffeurs).
class AdminCsvExport {
  AdminCsvExport._();

  static final _dateFmt = DateFormat('yyyy-MM-dd HH:mm');

  static Future<void> exportBookings(List<Booking> bookings) async {
    final rows = <List<String>>[
      [
        'bookingId',
        'status',
        'clientId',
        'driverId',
        'pickup',
        'destination',
        'price',
        'payment',
        'createdAt',
      ],
      ...bookings.map((b) => [
            b.bookingId ?? '',
            b.status ?? '',
            b.clientId ?? '',
            b.driverId ?? '',
            _csv(b.pickupAddress),
            _csv(b.destinationAddress),
            '${b.finalPrice ?? b.estimatedPrice ?? ''}',
            b.paymentMethod ?? '',
            _fmt(b.createdAt),
          ]),
    ];
    await _share(rows, 'dreba_reservations.csv');
  }

  static Future<void> exportDrivers(List<Driver> drivers) async {
    final rows = <List<String>>[
      [
        'driverId',
        'name',
        'phone',
        'serviceType',
        'isOnline',
        'isBlocked',
        'plate',
      ],
      ...drivers.map((d) => [
            d.driverId,
            _csv(d.fullName),
            d.phone ?? '',
            d.serviceType ?? '',
            '${d.isOnline == true}',
            '${d.isBlocked == true}',
            d.plate ?? '',
          ]),
    ];
    await _share(rows, 'dreba_chauffeurs.csv');
  }

  static Future<void> exportClients(List<Client> clients) async {
    final rows = <List<String>>[
      ['clientId', 'name', 'phone', 'referralCode', 'createdAt'],
      ...clients.map((c) => [
            c.clientId,
            _csv(c.fullName),
            c.phone ?? '',
            c.referralCode ?? '',
            _fmt(c.createdAt),
          ]),
    ];
    await _share(rows, 'dreba_clients.csv');
  }

  static String _csv(String? value) {
    final v = (value ?? '').replaceAll('"', '""');
    return '"$v"';
  }

  static String _fmt(DateTime? dt) =>
      dt != null ? _dateFmt.format(dt) : '';

  static Future<void> _share(List<List<String>> rows, String filename) async {
    final buffer = StringBuffer();
    for (final row in rows) {
      buffer.writeln(row.join(','));
    }
    final bytes = utf8.encode(buffer.toString());
    await shareExportBytes(
      bytes: bytes,
      filename: filename,
      mimeType: 'text/csv',
      text: 'Export Dreba',
    );
  }
}
