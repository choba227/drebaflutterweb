import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:geolocator/geolocator.dart';

import '../utils/firestore_payload_helper.dart';
import 'sentry_monitoring_service.dart';

/// Service de Sécurité — alertes SOS et traçage course pour l'admin.
class SecurityService {
  final FirebaseFirestore _firestore;

  SecurityService({FirebaseFirestore? firestore})
      : _firestore = firestore ?? FirebaseFirestore.instance;

  /// Déclenche une alerte SOS (client ou chauffeur) avec contexte course complet.
  Future<String> triggerSOS({
    required String bookingId,
    required String triggeredBy,
    required String actorId,
    String? clientId,
    String? driverId,
    required Position location,
  }) async {
    if (bookingId.isEmpty) {
      throw Exception('Référence course manquante pour le SOS.');
    }

    final bookingSnap =
        await _firestore.collection('bookings').doc(bookingId).get();
    final booking = bookingSnap.data() ?? <String, dynamic>{};

    Map<String, dynamic>? driverData;
    if ((driverId ?? booking['driverId']?.toString())?.isNotEmpty == true) {
      final dId = driverId ?? booking['driverId']?.toString() ?? '';
      final driverDoc = await _firestore.collection('drivers').doc(dId).get();
      if (driverDoc.exists) driverData = driverDoc.data();
    }

    Map<String, dynamic>? clientData;
    final resolvedClientId =
        clientId ?? booking['clientId']?.toString() ?? actorId;
    if (resolvedClientId.isNotEmpty) {
      final clientDoc =
          await _firestore.collection('clients').doc(resolvedClientId).get();
      if (clientDoc.exists) clientData = clientDoc.data();
    }

    final sosLocation = {
      'lat': location.latitude,
      'lng': location.longitude,
      'accuracy': location.accuracy,
      'speed': location.speed,
      'heading': location.heading,
      'altitude': location.altitude,
      'recordedAtMs': DateTime.now().millisecondsSinceEpoch,
    };

    final rideContext = _buildRideContext(
      booking: booking,
      bookingId: bookingId,
      clientData: clientData,
      driverData: driverData,
      sosLocation: sosLocation,
    );

    final alertData = <String, dynamic>{
      'bookingId': bookingId,
      'clientId': resolvedClientId,
      'driverId': driverId ?? booking['driverId'],
      'triggeredBy': triggeredBy,
      'actorId': actorId,
      'alertType': 'sos',
      'location': sosLocation,
      'rideContext': rideContext,
      'timestamp': FieldValue.serverTimestamp(),
      'status': 'active',
      'severity': 'critical',
      'priority': 'critical',
      'notifiedContacts': [],
      'notifiedAdmin': false,
      'resolvedAt': null,
    };

    try {
      final alertRef =
          await _firestore.collection('securityAlerts').add(alertData);
      final alertId = alertRef.id;

      await _firestore.collection('bookings').doc(bookingId).set({
        'lastSosAlertId': alertId,
        'lastSosAt': FieldValue.serverTimestamp(),
        'lastSosTriggeredBy': triggeredBy,
        'lastSosLocation': sosLocation,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

      await Future.wait([
        if (triggeredBy == 'client' && resolvedClientId.isNotEmpty)
          _notifyEmergencyContacts(
            resolvedClientId,
            location,
            bookingId,
            alertId,
          ),
        _notifyAdmin(
          alertId: alertId,
          bookingId: bookingId,
          clientId: resolvedClientId,
          driverId: driverId ?? booking['driverId']?.toString(),
          triggeredBy: triggeredBy,
          location: location,
          rideContext: rideContext,
        ),
        _logSecurityEvent(bookingId, 'sos_triggered', {
          'alertId': alertId,
          'triggeredBy': triggeredBy,
        }),
      ]);

      debugPrint('🚨 Alerte SOS ($triggeredBy): $alertId');
      unawaited(SentryMonitoringService.sosTriggered(
        bookingId: bookingId,
        triggeredBy: triggeredBy,
        actorId: actorId,
      ));
      return alertId;
    } catch (error) {
      debugPrint('❌ Erreur déclenchement SOS: $error');
      unawaited(SentryMonitoringService.trackError(
        'sos_trigger',
        error,
        context: {'bookingId': bookingId, 'triggeredBy': triggeredBy},
      ));
      rethrow;
    }
  }

  Map<String, dynamic> _buildRideContext({
    required Map<String, dynamic> booking,
    required String bookingId,
    required Map<String, dynamic> sosLocation,
    Map<String, dynamic>? clientData,
    Map<String, dynamic>? driverData,
  }) {
    List<Map<String, dynamic>> _normalizeTrail(dynamic raw) {
      if (raw is! List) return const [];
      return raw
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    }

    List<List<double>> _normalizeRoute(dynamic raw) {
      return FirestorePayloadHelper.decodeRouteCoordinatesFromFirestore(raw) ??
          const [];
    }

    final trail = _normalizeTrail(booking['rideLocationTrail']);
    final route = _normalizeRoute(booking['routeCoordinates']);
    final routeForFirestore =
        FirestorePayloadHelper.encodeRouteCoordinatesForFirestore(
              route.take(500).toList(),
            ) ??
            const <Map<String, double>>[];

    return {
      'bookingId': bookingId,
      'status': booking['status'],
      'rideStatus': booking['rideStatus'],
      'referenceCode': booking['referenceCode'],
      'pickupAddress': booking['pickupAddress'],
      'pickupLocation': booking['pickupLocation'],
      'destinationAddress': booking['destinationAddress'],
      'destinationLocation': booking['destinationLocation'],
      'stops': booking['stops'] ?? [],
      'estimatedPrice': booking['estimatedPrice'],
      'estimatedDistance': booking['estimatedDistance'],
      'estimatedDuration': booking['estimatedDuration'],
      'clientName': booking['clientName'] ??
          '${clientData?['firstName'] ?? ''} ${clientData?['lastName'] ?? ''}'
              .trim(),
      'clientPhone': booking['clientPhone'] ?? clientData?['phone'],
      'driverName': booking['driverName'] ??
          '${driverData?['firstName'] ?? ''} ${driverData?['lastName'] ?? ''}'
              .trim(),
      'driverPhone': booking['driverPhone'] ?? driverData?['phone'],
      'driverPlate': driverData?['plate'] ?? booking['vehiclePlate'],
      'driverVehicleBrand': driverData?['vehicleBrand'],
      'driverVehicleColor': driverData?['vehicleColor'],
      'driverServiceType': driverData?['serviceType'] ?? booking['serviceType'],
      'driverProfilePhotoUrl': driverData?['profilePhotoUrl'],
      'driverLocationAtSos': booking['driverLocation'],
      'clientLocationAtSos': booking['clientLocation'],
      'routeCoordinates': routeForFirestore,
      'rideLocationTrail': trail.length > 200
          ? trail.sublist(trail.length - 200)
          : trail,
      'sosLocation': sosLocation,
      'acceptedAt': booking['acceptedAt'],
      'rideStartedAt': booking['rideStartedAt'],
      'arrivedAt': booking['arrivedAt'],
    };
  }

  Future<void> _notifyEmergencyContacts(
    String clientId,
    Position location,
    String bookingId,
    String alertId,
  ) async {
    try {
      final clientDoc = await _firestore.collection('clients').doc(clientId).get();
      if (!clientDoc.exists) return;

      final clientData = clientDoc.data();
      final emergencyContacts =
          (clientData?['emergencyContacts'] as List?) ?? [];

      if (emergencyContacts.isEmpty) {
        debugPrint('⚠️ Aucun contact d\'urgence trouvé pour le client');
        return;
      }

      final locationUrl =
          'https://www.google.com/maps?q=${location.latitude},${location.longitude}';
      final message =
          '🚨 ALERTE URGENCE - ${clientData?['firstName'] ?? 'Client'} Dreba\n\n'
          'Position: $locationUrl\n'
          'Réservation: $bookingId\n'
          'Code alerte: $alertId\n\n'
          'Si vous ne recevez pas de nouvelles dans 10 minutes, contactez les secours.';

      for (final contact in emergencyContacts) {
        try {
          await _firestore.collection('securityNotifications').add({
            'alertId': alertId,
            'bookingId': bookingId,
            'contactName': contact['name'] ?? 'Contact',
            'contactPhone': contact['phone'] ?? '',
            'message': message,
            'locationUrl': locationUrl,
            'sentAt': FieldValue.serverTimestamp(),
            'status': 'sent',
          });
        } catch (error) {
          debugPrint('❌ Erreur notification ${contact['phone']}: $error');
        }
      }

      await _firestore.collection('securityAlerts').doc(alertId).update({
        'notifiedContacts': emergencyContacts
            .map((c) => {
                  'name': c['name'] ?? 'Contact',
                  'phone': c['phone'] ?? '',
                  'notifiedAt': FieldValue.serverTimestamp(),
                })
            .toList(),
      });
    } catch (error) {
      debugPrint('❌ Erreur notification contacts d\'urgence: $error');
    }
  }

  Future<void> _notifyAdmin({
    required String alertId,
    required String bookingId,
    required String clientId,
    String? driverId,
    required String triggeredBy,
    required Position location,
    required Map<String, dynamic> rideContext,
  }) async {
    try {
      final who = triggeredBy == 'driver' ? 'Chauffeur' : 'Client';
      await _firestore.collection('adminNotifications').add({
        'type': 'security_alert',
        'title': '🚨 ALERTE SOS — $who',
        'message':
            'SOS course $bookingId — ${rideContext['pickupAddress'] ?? 'pickup'} → ${rideContext['destinationAddress'] ?? 'destination'}',
        'alertId': alertId,
        'bookingId': bookingId,
        'clientId': clientId,
        'driverId': driverId,
        'triggeredBy': triggeredBy,
        'location': {
          'lat': location.latitude,
          'lng': location.longitude,
        },
        'rideContext': rideContext,
        'severity': 'critical',
        'priority': 'critical',
        'createdAt': FieldValue.serverTimestamp(),
        'read': false,
      });

      await _firestore.collection('securityAlerts').doc(alertId).update({
        'notifiedAdmin': true,
      });

      debugPrint('📧 Admin notifié de l\'alerte SOS');
    } catch (error) {
      debugPrint('❌ Erreur notification admin: $error');
    }
  }

  /// Vérifie les déviations de route
  Future<void> checkRouteDeviation({
    required String bookingId,
    required Position currentLocation,
    required List<Map<String, dynamic>> expectedRoute,
    double maxDeviationMeters = 500,
  }) async {
    if (expectedRoute.isEmpty) return;

    final deviation = _calculateDeviation(currentLocation, expectedRoute);

    if (deviation > maxDeviationMeters) {
      await _firestore.collection('securityAlerts').add({
        'bookingId': bookingId,
        'alertType': 'route_deviation',
        'deviationMeters': deviation.round(),
        'currentLocation': {
          'lat': currentLocation.latitude,
          'lng': currentLocation.longitude,
        },
        'expectedRoute': expectedRoute.take(10).toList(),
        'timestamp': FieldValue.serverTimestamp(),
        'status': 'active',
        'severity': 'medium',
      });

      await _logSecurityEvent(bookingId, 'route_deviation', {
        'deviationMeters': deviation.round(),
      });
    }
  }

  double _calculateDeviation(
      Position currentLocation, List<Map<String, dynamic>> expectedRoute) {
    double minDistance = double.infinity;

    for (final point in expectedRoute) {
      final lat = (point['lat'] ?? point['latitude']) as num?;
      final lng = (point['lng'] ?? point['longitude']) as num?;
      if (lat == null || lng == null) continue;

      final distance = Geolocator.distanceBetween(
        currentLocation.latitude,
        currentLocation.longitude,
        lat.toDouble(),
        lng.toDouble(),
      );
      if (distance < minDistance) {
        minDistance = distance;
      }
    }

    return minDistance;
  }

  Future<void> checkLongStop({
    required String bookingId,
    required Position location,
    required Duration stopDuration,
    Duration maxStopDuration = const Duration(minutes: 5),
  }) async {
    if (stopDuration > maxStopDuration) {
      await _firestore.collection('securityAlerts').add({
        'bookingId': bookingId,
        'alertType': 'long_stop',
        'stopDurationMinutes': stopDuration.inMinutes,
        'location': {
          'lat': location.latitude,
          'lng': location.longitude,
        },
        'timestamp': FieldValue.serverTimestamp(),
        'status': 'active',
        'severity': 'medium',
      });

      await _logSecurityEvent(bookingId, 'long_stop', {
        'stopDurationMinutes': stopDuration.inMinutes,
      });
    }
  }

  Future<void> checkExcessiveSpeed({
    required String bookingId,
    required double speedKmh,
    double maxSpeedKmh = 120,
  }) async {
    if (speedKmh > maxSpeedKmh) {
      await _firestore.collection('securityAlerts').add({
        'bookingId': bookingId,
        'alertType': 'excessive_speed',
        'speedKmh': speedKmh.round(),
        'maxSpeedKmh': maxSpeedKmh,
        'timestamp': FieldValue.serverTimestamp(),
        'status': 'active',
        'severity': 'low',
      });
    }
  }

  Future<void> checkRideDuration({
    required String bookingId,
    required int estimatedDurationMinutes,
    required int actualDurationMinutes,
    double tolerancePercent = 30,
  }) async {
    final maxDuration = estimatedDurationMinutes * (1 + tolerancePercent / 100);

    if (actualDurationMinutes > maxDuration) {
      await _firestore.collection('securityAlerts').add({
        'bookingId': bookingId,
        'alertType': 'extended_duration',
        'estimatedDurationMinutes': estimatedDurationMinutes,
        'actualDurationMinutes': actualDurationMinutes,
        'overageMinutes': actualDurationMinutes - estimatedDurationMinutes,
        'timestamp': FieldValue.serverTimestamp(),
        'status': 'active',
        'severity': 'medium',
      });
    }
  }

  Future<void> resolveAlert({
    required String alertId,
    String? resolvedBy,
    String? notes,
  }) async {
    await _firestore.collection('securityAlerts').doc(alertId).update({
      'status': 'resolved',
      'resolvedAt': FieldValue.serverTimestamp(),
      if (resolvedBy != null) 'resolvedBy': resolvedBy,
      if (notes != null) 'resolutionNotes': notes,
    });
  }

  Future<void> _logSecurityEvent(
    String bookingId,
    String eventType,
    Map<String, dynamic> data,
  ) async {
    try {
      await _firestore.collection('securityEvents').add({
        'bookingId': bookingId,
        'eventType': eventType,
        'data': data,
        'timestamp': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      debugPrint('⚠️ logSecurityEvent: $e');
    }
  }
}
