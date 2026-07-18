import 'package:cloud_firestore/cloud_firestore.dart';

class Driver {
  final String driverId;
  final String phone;
  final String firstName;
  final String lastName;
  final String? email;
  final String? license;
  final String? plate;
  final String status; // pending, approved, rejected
  final bool isOnline;
  final bool isBlocked;
  final String? blockReason;
  final String? blockMessage;
  final String? serviceType; // simple, standard, vip
  final String? vehicleBrand;
  final String? vehicleColor;
  /// Hash SHA-256 du mot de passe local (connexion par numéro). Champ Firestore : `pinHash`.
  final String? pinHash;
  final bool? locationSharingAccepted;
  final Map<String, dynamic>? location;
  final String? profilePhotoUrl;
  final String? vehiclePhotoUrl;
  final String? licensePhotoUrl;
  final String? identityCardPhotoUrl;
  final String? nitaQrCode; // QR code du compte NITA du chauffeur
  final String? amanaQrCode; // QR code du compte AMANA du chauffeur
  final String? firebaseUid;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  // Indique si le chauffeur est actuellement occupé par une course
  final bool? isOccupied;
  // Informations sur la course en cours (si applicable)
  final String? currentBookingId;
  final String? currentBookingStatus;
  final bool postApprovalOnboardingCompleted;
  /// ISO / Timestamp Firestore — formation hub terminée.
  final DateTime? trainingCompletedAt;
  /// Version de formation validée (ex. 2 = hub Uber).
  final int? trainingVersion;

  Driver({
    required this.driverId,
    required this.phone,
    required this.firstName,
    required this.lastName,
    this.email,
    this.license,
    this.plate,
    required this.status,
    this.isOnline = false,
    this.isBlocked = false,
    this.blockReason,
    this.blockMessage,
    this.serviceType,
    this.vehicleBrand,
    this.vehicleColor,
    this.pinHash,
    this.locationSharingAccepted,
    this.location,
    this.profilePhotoUrl,
    this.vehiclePhotoUrl,
    this.licensePhotoUrl,
    this.identityCardPhotoUrl,
    this.nitaQrCode,
    this.amanaQrCode,
    this.firebaseUid,
    this.createdAt,
    this.updatedAt,
    this.isOccupied,
    this.currentBookingId,
    this.currentBookingStatus,
    this.postApprovalOnboardingCompleted = false,
    this.trainingCompletedAt,
    this.trainingVersion,
  });

  factory Driver.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>? ?? {};
    final fallbackId = doc.id.isNotEmpty ? doc.id : 'driver_${doc.id}';
    final rawDriverId = data['driverId']?.toString().trim();
    final driverId = (rawDriverId != null && rawDriverId.isNotEmpty) ? rawDriverId : fallbackId;
    return Driver(
      driverId: driverId,
      phone: data['phone']?.toString() ?? '',
      firstName: data['firstName']?.toString() ?? '',
      lastName: data['lastName']?.toString() ?? '',
      email: data['email']?.toString(),
      license: data['license']?.toString(),
      plate: data['plate']?.toString(),
      status: data['status']?.toString() ?? 'pending',
      isOnline: data['isOnline'] == true,
      isBlocked: data['isBlocked'] == true,
      blockReason: data['blockReason']?.toString(),
      blockMessage: data['blockMessage']?.toString(),
      serviceType: data['serviceType']?.toString(),
      vehicleBrand: data['vehicleBrand']?.toString(),
      vehicleColor: data['vehicleColor']?.toString(),
      pinHash: data['pinHash']?.toString(),
      locationSharingAccepted: data['locationSharingAccepted'] as bool?,
      location: data['location'] is Map ? Map<String, dynamic>.from(data['location'] as Map) : null,
      profilePhotoUrl: data['profilePhotoUrl']?.toString(),
      vehiclePhotoUrl: data['vehiclePhotoUrl']?.toString(),
      licensePhotoUrl: data['licensePhotoUrl']?.toString(),
      identityCardPhotoUrl: data['identityCardPhotoUrl']?.toString(),
      nitaQrCode: data['nitaQrCode']?.toString(),
      amanaQrCode: data['amanaQrCode']?.toString(),
      firebaseUid: data['firebaseUid']?.toString(),
      createdAt: (data['createdAt'] is Timestamp) ? (data['createdAt'] as Timestamp).toDate() : null,
      updatedAt: (data['updatedAt'] is Timestamp) ? (data['updatedAt'] as Timestamp).toDate() : null,
      isOccupied: data['isOccupied'] as bool?,
      currentBookingId: data['currentBookingId']?.toString(),
      currentBookingStatus: data['currentBookingStatus']?.toString(),
      postApprovalOnboardingCompleted:
          data['postApprovalOnboardingCompleted'] == true,
      trainingCompletedAt: _parseDateTime(data['trainingCompletedAt']),
      trainingVersion: (data['trainingVersion'] as num?)?.toInt(),
    );
  }

  static DateTime? _parseDateTime(dynamic value) {
    if (value is Timestamp) return value.toDate();
    if (value is String && value.isNotEmpty) {
      return DateTime.tryParse(value);
    }
    return null;
  }

  Map<String, dynamic> toFirestore() {
    return {
      'driverId': driverId,
      'phone': phone,
      'firstName': firstName,
      'lastName': lastName,
      if (email != null) 'email': email,
      if (license != null) 'license': license,
      if (plate != null) 'plate': plate,
      'status': status,
      'isOnline': isOnline,
      'isBlocked': isBlocked,
      if (serviceType != null) 'serviceType': serviceType,
      if (vehicleBrand != null) 'vehicleBrand': vehicleBrand,
      if (vehicleColor != null) 'vehicleColor': vehicleColor,
      if (pinHash != null) 'pinHash': pinHash,
      if (locationSharingAccepted != null) 'locationSharingAccepted': locationSharingAccepted,
      if (location != null) 'location': location,
      if (profilePhotoUrl != null) 'profilePhotoUrl': profilePhotoUrl,
      if (vehiclePhotoUrl != null) 'vehiclePhotoUrl': vehiclePhotoUrl,
      if (licensePhotoUrl != null) 'licensePhotoUrl': licensePhotoUrl,
      if (identityCardPhotoUrl != null) 'identityCardPhotoUrl': identityCardPhotoUrl,
      if (nitaQrCode != null) 'nitaQrCode': nitaQrCode,
      if (amanaQrCode != null) 'amanaQrCode': amanaQrCode,
      if (firebaseUid != null) 'firebaseUid': firebaseUid,
      if (isOccupied != null) 'isOccupied': isOccupied,
      if (currentBookingId != null) 'currentBookingId': currentBookingId,
      if (currentBookingStatus != null) 'currentBookingStatus': currentBookingStatus,
      'createdAt': createdAt ?? FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    };
  }

  String get fullName => '$firstName $lastName';
}
