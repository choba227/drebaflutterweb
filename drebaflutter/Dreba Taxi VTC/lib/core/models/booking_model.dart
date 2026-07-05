import 'package:cloud_firestore/cloud_firestore.dart';

import '../utils/ride_mode_helper.dart';

class Booking {
  final String? bookingId;
  final String
      status; // pending, accepted, rejected, completed, cancelled, in_progress
  final String pickupAddress;
  final Map<String, dynamic> pickupLocation;
  final String? destinationAddress;
  final Map<String, dynamic>? destinationLocation;
  final List<Map<String, dynamic>>? stops;
  final String? clientId;
  final String? clientName;
  final String? clientPhone;
  final String? driverId;
  final String? driverName;
  final String? driverPhone;
  final Map<String, dynamic>? driverLocation;
  final Map<String, dynamic>? clientLocation;
  final String? serviceType; // simple, standard, vip
  final String? taxiCategory;
  final String? rideMode; // solo
  final int? seatsRequested; // toujours 1 (compatibilité historique)
  final String? paymentMethod; // nita, amana, cash
  final String? paymentTiming; // now, after
  final double? estimatedPrice;
  /// Prix verrouillé à l'acceptation (ou au devis).
  final double? lockedPrice;
  /// Prix devis client au moment de la réservation.
  final double? quotedPrice;
  /// Snapshot promo/tarif au devis (évite recalcul promo en fin de course).
  final Map<String, dynamic>? priceQuoteSnapshot;
  /// Prix final enregistré à la clôture de course (prioritaire pour parrainage / compta).
  final double? finalPrice;
  /// Kilomètres (convention flux réservation).
  final double? estimatedDistance;
  /// Minutes (convention flux réservation).
  final int? estimatedDuration;
  /// Multiplicateur offre/demande (> 1 = majoration appliquée au prix verrouillé).
  final double? surgeMultiplier;
  final List<List<double>>? routeCoordinates;
  final String? payerName;
  final String? payerPhone;
  final String? passengerName;
  final String? passengerPhone;
  final bool? isPaidForSomeoneElse;
  final DateTime? scheduledDateTime;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final String? cancelReason;
  final String? cancelReasonCustom;
  final DateTime? cancelledAt;
  final String? cancelledBy;
  final double? commissionDeducted;
  final DateTime? commissionDeductedAt;
  final bool? commissionRefunded;
  final DateTime? commissionRefundedAt;

  /// Instant d'arrivée chauffeur au point de prise en charge.
  final DateTime? arrivedAt;

  /// État détaillé de la course : driver_approaching, arrived, departed, en_route, arrived_destination
  final String? rideStatus;

  /// Instant de départ effectif (quand le chauffeur a mis « Départ »), pour calcul de la durée réelle.
  final DateTime? rideStartedAt;

  /// Référence affichée type N°1-130125 (N° du jour + DDMMYY)
  final String? referenceCode;

  /// Chauffeurs ayant refusé cette demande (refus local, la course reste visible aux autres).
  final List<String> rejectedByDriverIds;

  Booking({
    this.bookingId,
    required this.status,
    required this.pickupAddress,
    required this.pickupLocation,
    this.destinationAddress,
    this.destinationLocation,
    this.stops,
    this.clientId,
    this.clientName,
    this.clientPhone,
    this.driverId,
    this.driverName,
    this.driverPhone,
    this.driverLocation,
    this.clientLocation,
    this.serviceType,
    this.taxiCategory,
    this.rideMode,
    this.seatsRequested,
    this.paymentMethod,
    this.paymentTiming,
    this.estimatedPrice,
    this.lockedPrice,
    this.quotedPrice,
    this.priceQuoteSnapshot,
    this.finalPrice,
    this.estimatedDistance,
    this.estimatedDuration,
    this.surgeMultiplier,
    this.routeCoordinates,
    this.payerName,
    this.payerPhone,
    this.passengerName,
    this.passengerPhone,
    this.isPaidForSomeoneElse,
    this.scheduledDateTime,
    this.createdAt,
    this.updatedAt,
    this.cancelReason,
    this.cancelReasonCustom,
    this.cancelledAt,
    this.cancelledBy,
    this.commissionDeducted,
    this.commissionDeductedAt,
    this.commissionRefunded,
    this.commissionRefundedAt,
    this.arrivedAt,
    this.rideStatus,
    this.rideStartedAt,
    this.referenceCode,
    this.rejectedByDriverIds = const [],
  });

  factory Booking.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>;
    return Booking(
      bookingId: doc.id,
      status: data['status'] ?? 'pending',
      pickupAddress: data['pickupAddress'] ?? '',
      pickupLocation: _mapFromFirestore(data['pickupLocation']),
      destinationAddress: data['destinationAddress'],
      destinationLocation: _optionalMapFromFirestore(data['destinationLocation']),
      stops: _stopsFromFirestore(data['stops']),
      clientId: data['clientId'],
      clientName: data['clientName'],
      clientPhone: data['clientPhone'],
      driverId: data['driverId'],
      driverName: data['driverName'],
      driverPhone: data['driverPhone'],
      driverLocation: data['driverLocation'],
      clientLocation: data['clientLocation'],
      serviceType: data['serviceType'],
      taxiCategory: data['taxiCategory'],
      rideMode: RideModeHelper.normalize(data['rideMode']),
      seatsRequested: RideModeHelper.seatsRequested(data['seatsRequested']),
      paymentMethod: data['paymentMethod'],
      paymentTiming: data['paymentTiming'],
      estimatedPrice: (data['estimatedPrice'] as num?)?.toDouble(),
      lockedPrice: (data['lockedPrice'] as num?)?.toDouble(),
      quotedPrice: (data['quotedPrice'] as num?)?.toDouble(),
      priceQuoteSnapshot: data['priceQuoteSnapshot'] is Map
          ? Map<String, dynamic>.from(data['priceQuoteSnapshot'] as Map)
          : null,
      finalPrice: (data['finalPrice'] as num?)?.toDouble(),
      estimatedDistance: (data['estimatedDistance'] as num?)?.toDouble(),
      estimatedDuration: _intFromFirestore(data['estimatedDuration']),
      surgeMultiplier: (data['surgeMultiplier'] as num?)?.toDouble(),
      routeCoordinates: _routeCoordinatesFromFirestore(data['routeCoordinates']),
      payerName: data['payerName'],
      payerPhone: data['payerPhone'],
      passengerName: data['passengerName'],
      passengerPhone: data['passengerPhone'],
      isPaidForSomeoneElse: data['isPaidForSomeoneElse'],
      scheduledDateTime: (data['scheduledDateTime'] as Timestamp?)?.toDate(),
      createdAt: (data['createdAt'] as Timestamp?)?.toDate(),
      updatedAt: (data['updatedAt'] as Timestamp?)?.toDate(),
      cancelReason: data['cancelReason'],
      cancelReasonCustom: data['cancelReasonCustom'],
      cancelledAt: (data['cancelledAt'] as Timestamp?)?.toDate(),
      cancelledBy: data['cancelledBy'],
      commissionDeducted: (data['commissionDeducted'] as num?)?.toDouble(),
      commissionDeductedAt:
          (data['commissionDeductedAt'] as Timestamp?)?.toDate(),
      commissionRefunded: _boolFromFirestore(data['commissionRefunded']),
      commissionRefundedAt:
          (data['commissionRefundedAt'] as Timestamp?)?.toDate(),
      arrivedAt: (data['arrivedAt'] as Timestamp?)?.toDate(),
      rideStatus: data['rideStatus'],
      rideStartedAt: (data['rideStartedAt'] as Timestamp?)?.toDate(),
      referenceCode: data['referenceCode'] as String?,
      rejectedByDriverIds: data['rejectedByDriverIds'] != null
          ? List<String>.from(data['rejectedByDriverIds'])
          : const [],
    );
  }

  Map<String, dynamic> toFirestore({bool isUpdate = false}) {
    final map = <String, dynamic>{
      'status': status,
      'pickupAddress': pickupAddress,
      'pickupLocation': pickupLocation,
      if (destinationAddress != null) 'destinationAddress': destinationAddress,
      if (destinationLocation != null)
        'destinationLocation': destinationLocation,
      if (stops != null) 'stops': stops,
      if (clientId != null) 'clientId': clientId,
      if (clientName != null) 'clientName': clientName,
      if (clientPhone != null) 'clientPhone': clientPhone,
      if (driverId != null) 'driverId': driverId,
      if (driverName != null) 'driverName': driverName,
      if (driverPhone != null) 'driverPhone': driverPhone,
      if (driverLocation != null) 'driverLocation': driverLocation,
      if (clientLocation != null) 'clientLocation': clientLocation,
      if (serviceType != null) 'serviceType': serviceType,
      if (taxiCategory != null) 'taxiCategory': taxiCategory,
      'rideMode': RideModeHelper.solo,
      'seatsRequested': RideModeHelper.seatsRequested(seatsRequested),
      if (paymentMethod != null) 'paymentMethod': paymentMethod,
      if (paymentTiming != null) 'paymentTiming': paymentTiming,
      if (estimatedPrice != null) 'estimatedPrice': estimatedPrice,
      if (lockedPrice != null) 'lockedPrice': lockedPrice,
      if (quotedPrice != null) 'quotedPrice': quotedPrice,
      if (priceQuoteSnapshot != null) 'priceQuoteSnapshot': priceQuoteSnapshot,
      if (estimatedDistance != null) 'estimatedDistance': estimatedDistance,
      if (estimatedDuration != null) 'estimatedDuration': estimatedDuration,
      if (surgeMultiplier != null && surgeMultiplier! > 0)
        'surgeMultiplier': surgeMultiplier,
      if (routeCoordinates != null) 'routeCoordinates': routeCoordinates,
      if (payerName != null) 'payerName': payerName,
      if (payerPhone != null) 'payerPhone': payerPhone,
      if (passengerName != null) 'passengerName': passengerName,
      if (passengerPhone != null) 'passengerPhone': passengerPhone,
      if (isPaidForSomeoneElse != null)
        'isPaidForSomeoneElse': isPaidForSomeoneElse,
      if (scheduledDateTime != null)
        'scheduledDateTime': Timestamp.fromDate(scheduledDateTime!),
      if (referenceCode != null) 'referenceCode': referenceCode,
      'updatedAt': FieldValue.serverTimestamp(),
    };

    // Aligné avec la version web : createdAt seulement à la création
    if (!isUpdate) {
      map['createdAt'] = FieldValue.serverTimestamp();
    }

    return map;
  }

  static Map<String, dynamic> _mapFromFirestore(dynamic value) {
    if (value is Map<String, dynamic>) return value;
    if (value is Map) return Map<String, dynamic>.from(value);
    return {};
  }

  static Map<String, dynamic>? _optionalMapFromFirestore(dynamic value) {
    if (value == null) return null;
    if (value is Map<String, dynamic>) return value;
    if (value is Map) return Map<String, dynamic>.from(value);
    return null;
  }

  static List<Map<String, dynamic>>? _stopsFromFirestore(dynamic value) {
    if (value == null) return null;
    if (value is! List) return null;
    return value
        .whereType<Map>()
        .map((entry) => Map<String, dynamic>.from(entry))
        .toList();
  }

  static int? _intFromFirestore(dynamic value) {
    if (value == null) return null;
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value);
    return null;
  }

  static bool? _boolFromFirestore(dynamic value) {
    if (value == null) return null;
    if (value is bool) return value;
    if (value is num) return value != 0;
    if (value is String) {
      final normalized = value.trim().toLowerCase();
      if (normalized == 'true' || normalized == '1') return true;
      if (normalized == 'false' || normalized == '0') return false;
    }
    return null;
  }

  static List<List<double>>? _routeCoordinatesFromFirestore(dynamic value) {
    if (value == null) return null;
    if (value is! List) return null;
    final coordinates = <List<double>>[];
    for (final entry in value) {
      if (entry is! List) continue;
      final point = <double>[];
      for (final coordinate in entry) {
        if (coordinate is num) {
          point.add(coordinate.toDouble());
        } else if (coordinate is String) {
          final parsed = double.tryParse(coordinate);
          if (parsed != null) point.add(parsed);
        }
      }
      if (point.length >= 2) coordinates.add(point);
    }
    return coordinates.isEmpty ? null : coordinates;
  }
}
