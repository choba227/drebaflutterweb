import 'package:cloud_firestore/cloud_firestore.dart';

/// Facture détaillée d'une course - enregistrée pour admin, client, chauffeur
class RideInvoice {
  final String? invoiceId;
  final String bookingId;
  final String? clientId;
  final String? clientPhone;
  final String? driverId;
  final String rideMode; // solo

  // Détails tarifaires
  final double baseFare;
  final double distanceKm;
  final int durationMinutes;
  final double distanceAmount;
  final double durationAmount;
  final double subtotal;
  final double promoDiscount;
  final double totalBeforeCommission;
  final double commissionTotal;
  final double taxesAmount;
  final double drebaAmount;
  final double finalPrice;
  final double driverEarnings;
  final double? tipAmount;

  // Métadonnées
  final String? paymentMethod;
  final String? paymentStatus;
  final String? qrCodeUsed; // QR code utilisé pour paiement NITA/AMANA
  final bool promoActive;
  final DateTime? completedAt;
  final DateTime? createdAt;

  const RideInvoice({
    this.invoiceId,
    required this.bookingId,
    this.clientId,
    this.clientPhone,
    this.driverId,
    this.rideMode = 'solo',
    required this.baseFare,
    required this.distanceKm,
    required this.durationMinutes,
    required this.distanceAmount,
    required this.durationAmount,
    required this.subtotal,
    required this.promoDiscount,
    required this.totalBeforeCommission,
    required this.commissionTotal,
    required this.taxesAmount,
    required this.drebaAmount,
    required this.finalPrice,
    required this.driverEarnings,
    this.tipAmount,
    this.paymentMethod,
    this.paymentStatus,
    this.qrCodeUsed,
    this.promoActive = false,
    this.completedAt,
    this.createdAt,
  });

  static double _toDouble(dynamic v) {
    if (v == null) return 0.0;
    if (v is num) return v.toDouble();
    if (v is String) return double.tryParse(v) ?? 0.0;
    return 0.0;
  }

  static double? _toDoubleOrNull(dynamic v) {
    if (v == null) return null;
    if (v is num) return v.toDouble();
    if (v is String) return double.tryParse(v);
    return null;
  }

  static int _toInt(dynamic v) {
    if (v == null) return 0;
    if (v is int) return v;
    if (v is num) return v.toInt();
    if (v is String) return int.tryParse(v) ?? 0;
    return 0;
  }

  static String _normalizeRideMode(dynamic value) {
    final raw = (value ?? '').toString().trim().toLowerCase();
    if (raw == 'solo' || raw == 'seul') return 'solo';
    // Anciennes réservations (normal / partagé) : affichage et factures en mode seul.
    if (raw.isEmpty || raw == 'normal' || raw == 'partage' || raw == 'shared') {
      return 'solo';
    }
    return 'solo';
  }

  factory RideInvoice.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>? ?? {};
    return RideInvoice(
      invoiceId: doc.id,
      bookingId: data['bookingId'] ?? '',
      clientId: data['clientId'],
      clientPhone: data['clientPhone'],
      driverId: data['driverId'],
      rideMode: _normalizeRideMode(data['rideMode']),
      baseFare: _toDouble(data['baseFare']),
      distanceKm: _toDouble(data['distanceKm']),
      durationMinutes: _toInt(data['durationMinutes']),
      distanceAmount: _toDouble(data['distanceAmount']),
      durationAmount: _toDouble(data['durationAmount']),
      subtotal: _toDouble(data['subtotal']),
      promoDiscount: _toDouble(data['promoDiscount']),
      totalBeforeCommission: _toDouble(data['totalBeforeCommission']),
      commissionTotal: _toDouble(data['commissionTotal']),
      taxesAmount: _toDouble(data['taxesAmount']),
      drebaAmount: _toDouble(data['drebaAmount']),
      finalPrice: _toDouble(data['finalPrice']),
      driverEarnings: _toDouble(data['driverEarnings']),
      tipAmount: _toDoubleOrNull(data['tipAmount']),
      paymentMethod: data['paymentMethod'],
      paymentStatus: data['paymentStatus'],
      qrCodeUsed: data['qrCodeUsed'],
      promoActive: data['promoActive'] as bool? ?? false,
      completedAt: (data['completedAt'] as Timestamp?)?.toDate(),
      createdAt: (data['createdAt'] as Timestamp?)?.toDate(),
    );
  }

  Map<String, dynamic> toFirestore() => {
        'bookingId': bookingId,
        if (clientId != null) 'clientId': clientId,
        if (clientPhone != null) 'clientPhone': clientPhone,
        if (driverId != null) 'driverId': driverId,
        'rideMode': _normalizeRideMode(rideMode),
        'baseFare': baseFare,
        'distanceKm': distanceKm,
        'durationMinutes': durationMinutes,
        'distanceAmount': distanceAmount,
        'durationAmount': durationAmount,
        'subtotal': subtotal,
        'promoDiscount': promoDiscount,
        'totalBeforeCommission': totalBeforeCommission,
        'commissionTotal': commissionTotal,
        'taxesAmount': taxesAmount,
        'drebaAmount': drebaAmount,
        'finalPrice': finalPrice,
        'driverEarnings': driverEarnings,
        if (tipAmount != null) 'tipAmount': tipAmount,
        if (paymentMethod != null) 'paymentMethod': paymentMethod,
        if (paymentStatus != null) 'paymentStatus': paymentStatus,
        if (qrCodeUsed != null) 'qrCodeUsed': qrCodeUsed,
        'promoActive': promoActive,
        if (completedAt != null)
          'completedAt': Timestamp.fromDate(completedAt!),
        'createdAt': FieldValue.serverTimestamp(),
      };
}
