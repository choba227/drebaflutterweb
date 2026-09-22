import '../../../core/services/niger_locations_service.dart';

/// Liaison interurbaine publiée automatiquement (indépendante des courses VTC).
class BusLeg {
  const BusLeg({
    required this.companyId,
    required this.companyName,
    required this.fromId,
    required this.toId,
    required this.hour,
    required this.minute,
    required this.durationMinutes,
    required this.priceFcfa,
    this.capacity = 49,
  });

  final String companyId;
  final String companyName;
  final String fromId;
  final String toId;
  final int hour;
  final int minute;
  final int durationMinutes;
  final int priceFcfa;
  final int capacity;
}

class BusTrip {
  const BusTrip({
    required this.id,
    required this.companyId,
    required this.companyName,
    required this.fromId,
    required this.toId,
    required this.fromName,
    required this.toName,
    required this.departure,
    required this.arrival,
    required this.durationMinutes,
    required this.priceFcfa,
    required this.capacity,
  });

  final String id;
  final String companyId;
  final String companyName;
  final String fromId;
  final String toId;
  final String fromName;
  final String toName;
  final DateTime departure;
  final DateTime arrival;
  final int durationMinutes;
  final int priceFcfa;
  final int capacity;

  int totalFor(int passengers) => priceFcfa * passengers;

  bool get arrivesNextDay =>
      arrival.year != departure.year ||
      arrival.month != departure.month ||
      arrival.day != departure.day;
}

/// Villes desservies, Niamey en tête.
const List<String> busCityIds = [
  'niamey',
  'dosso',
  'tillaberi',
  'tahoua',
  'maradi',
  'zinder',
  'agadez',
  'diffa',
];

/// Grille quotidienne. Les retours sont des départs distincts, pas des courses VTC.
const List<BusLeg> busLegs = [
  BusLeg(
    companyId: 'salim_transport',
    companyName: 'Salim Transport',
    fromId: 'niamey',
    toId: 'dosso',
    hour: 8,
    minute: 0,
    durationMinutes: 180,
    priceFcfa: 4000,
  ),
  BusLeg(
    companyId: 'salim_transport',
    companyName: 'Salim Transport',
    fromId: 'niamey',
    toId: 'dosso',
    hour: 15,
    minute: 0,
    durationMinutes: 180,
    priceFcfa: 4000,
  ),
  BusLeg(
    companyId: 'salim_transport',
    companyName: 'Salim Transport',
    fromId: 'dosso',
    toId: 'niamey',
    hour: 7,
    minute: 30,
    durationMinutes: 180,
    priceFcfa: 4000,
  ),
  BusLeg(
    companyId: 'salim_transport',
    companyName: 'Salim Transport',
    fromId: 'dosso',
    toId: 'niamey',
    hour: 16,
    minute: 30,
    durationMinutes: 180,
    priceFcfa: 4000,
  ),
  BusLeg(
    companyId: 'salim_transport',
    companyName: 'Salim Transport',
    fromId: 'niamey',
    toId: 'tillaberi',
    hour: 9,
    minute: 0,
    durationMinutes: 120,
    priceFcfa: 3000,
  ),
  BusLeg(
    companyId: 'salim_transport',
    companyName: 'Salim Transport',
    fromId: 'tillaberi',
    toId: 'niamey',
    hour: 14,
    minute: 0,
    durationMinutes: 120,
    priceFcfa: 3000,
  ),
  BusLeg(
    companyId: 'salim_transport',
    companyName: 'Salim Transport',
    fromId: 'niamey',
    toId: 'tahoua',
    hour: 6,
    minute: 30,
    durationMinutes: 480,
    priceFcfa: 9000,
  ),
  BusLeg(
    companyId: 'salim_transport',
    companyName: 'Salim Transport',
    fromId: 'niamey',
    toId: 'tahoua',
    hour: 18,
    minute: 0,
    durationMinutes: 480,
    priceFcfa: 9000,
  ),
  BusLeg(
    companyId: 'salim_transport',
    companyName: 'Salim Transport',
    fromId: 'tahoua',
    toId: 'niamey',
    hour: 6,
    minute: 0,
    durationMinutes: 480,
    priceFcfa: 9000,
  ),
  BusLeg(
    companyId: 'amana_vip',
    companyName: 'Amana VIP',
    fromId: 'niamey',
    toId: 'maradi',
    hour: 7,
    minute: 0,
    durationMinutes: 600,
    priceFcfa: 12000,
  ),
  BusLeg(
    companyId: 'nizar_transport',
    companyName: 'Nizar Transport',
    fromId: 'niamey',
    toId: 'maradi',
    hour: 16,
    minute: 30,
    durationMinutes: 600,
    priceFcfa: 11000,
  ),
  BusLeg(
    companyId: 'amana_vip',
    companyName: 'Amana VIP',
    fromId: 'maradi',
    toId: 'niamey',
    hour: 6,
    minute: 30,
    durationMinutes: 600,
    priceFcfa: 12000,
  ),
  BusLeg(
    companyId: 'amana_vip',
    companyName: 'Amana VIP',
    fromId: 'niamey',
    toId: 'zinder',
    hour: 6,
    minute: 0,
    durationMinutes: 840,
    priceFcfa: 18000,
  ),
  BusLeg(
    companyId: 'nizar_transport',
    companyName: 'Nizar Transport',
    fromId: 'niamey',
    toId: 'zinder',
    hour: 20,
    minute: 0,
    durationMinutes: 840,
    priceFcfa: 16500,
  ),
  BusLeg(
    companyId: 'amana_vip',
    companyName: 'Amana VIP',
    fromId: 'zinder',
    toId: 'niamey',
    hour: 6,
    minute: 0,
    durationMinutes: 840,
    priceFcfa: 18000,
  ),
  BusLeg(
    companyId: 'amana_vip',
    companyName: 'Amana VIP',
    fromId: 'niamey',
    toId: 'agadez',
    hour: 5,
    minute: 30,
    durationMinutes: 960,
    priceFcfa: 22000,
  ),
  BusLeg(
    companyId: 'amana_vip',
    companyName: 'Amana VIP',
    fromId: 'agadez',
    toId: 'niamey',
    hour: 5,
    minute: 0,
    durationMinutes: 960,
    priceFcfa: 22000,
  ),
  BusLeg(
    companyId: 'nizar_transport',
    companyName: 'Nizar Transport',
    fromId: 'niamey',
    toId: 'diffa',
    hour: 6,
    minute: 0,
    durationMinutes: 1080,
    priceFcfa: 25000,
  ),
  BusLeg(
    companyId: 'nizar_transport',
    companyName: 'Nizar Transport',
    fromId: 'diffa',
    toId: 'niamey',
    hour: 5,
    minute: 30,
    durationMinutes: 1080,
    priceFcfa: 25000,
  ),
];

List<NigerLocation> busCities() {
  return [
    for (final id in busCityIds)
      if (NigerLocationsService.findLocationById(id) != null)
        NigerLocationsService.findLocationById(id)!,
  ];
}

/// Départs du jour, générés à partir de la grille. Les cars déjà partis sont exclus.
List<BusTrip> searchBusTrips({
  required String fromId,
  required String toId,
  required DateTime date,
  DateTime? now,
}) {
  if (fromId.isEmpty || toId.isEmpty || fromId == toId) return const [];
  final clock = now ?? DateTime.now();
  final day = DateTime(date.year, date.month, date.day);
  final today = DateTime(clock.year, clock.month, clock.day);
  if (day.isBefore(today)) return const [];

  final fromName = NigerLocationsService.findLocationById(fromId)?.name ?? fromId;
  final toName = NigerLocationsService.findLocationById(toId)?.name ?? toId;
  final trips = <BusTrip>[];

  for (final leg in busLegs) {
    if (leg.fromId != fromId || leg.toId != toId) continue;
    final departure = DateTime(day.year, day.month, day.day, leg.hour, leg.minute);
    if (!departure.isAfter(clock)) continue;
    final arrival = departure.add(Duration(minutes: leg.durationMinutes));
    final hh = leg.hour.toString().padLeft(2, '0');
    final mm = leg.minute.toString().padLeft(2, '0');
    final y = day.year.toString().padLeft(4, '0');
    final m = day.month.toString().padLeft(2, '0');
    final d = day.day.toString().padLeft(2, '0');
    trips.add(
      BusTrip(
        id: '${leg.companyId}_${leg.fromId}_${leg.toId}_$y$m$d$hh$mm',
        companyId: leg.companyId,
        companyName: leg.companyName,
        fromId: fromId,
        toId: toId,
        fromName: fromName,
        toName: toName,
        departure: departure,
        arrival: arrival,
        durationMinutes: leg.durationMinutes,
        priceFcfa: leg.priceFcfa,
        capacity: leg.capacity,
      ),
    );
  }

  trips.sort((a, b) => a.departure.compareTo(b.departure));
  return trips;
}

String formatBusClock(DateTime time) {
  final h = time.hour.toString().padLeft(2, '0');
  final m = time.minute.toString().padLeft(2, '0');
  return '$h:$m';
}

String formatBusDuration(int minutes) {
  final h = minutes ~/ 60;
  final m = minutes % 60;
  if (h == 0) return '$m min';
  if (m == 0) return '$h h';
  return '$h h $m';
}

String formatBusPrice(int fcfa) {
  final digits = fcfa.abs().toString();
  final buf = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) buf.write('\u00A0');
    buf.write(digits[i]);
  }
  final sign = fcfa < 0 ? '-' : '';
  return '$sign$buf F';
}

String busReferenceFromId(String id) {
  final clean = id.replaceAll(RegExp(r'[^A-Za-z0-9]'), '').toUpperCase();
  final tail = clean.length >= 6 ? clean.substring(clean.length - 6) : clean.padLeft(6, '0');
  return 'DRB-$tail';
}

String busStatusLabel(String? status) {
  switch ((status ?? '').trim()) {
    case 'pending':
      return 'En attente';
    case 'confirmed':
      return 'Confirmé';
    case 'cancelled':
      return 'Annulé';
    default:
      final raw = (status ?? '').trim();
      return raw.isEmpty ? 'En attente' : raw;
  }
}

int seatsRemaining({required int capacity, required int taken}) {
  final left = capacity - taken;
  if (left < 0) return 0;
  if (left > capacity) return capacity;
  return left;
}
