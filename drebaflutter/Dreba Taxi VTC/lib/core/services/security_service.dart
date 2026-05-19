import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:geolocator/geolocator.dart';

/// Service de Sécurité Anti-Kidnapping
/// Gère les alertes SOS, détection d'anomalies, et vérifications de sécurité
class SecurityService {
  final FirebaseFirestore _firestore;

  SecurityService() : _firestore = FirebaseFirestore.instance;

  /// Déclenche une alerte SOS
  Future<String> triggerSOS({
    required String bookingId,
    required String clientId,
    String? driverId,
    required Position location,
  }) async {
    if (bookingId.isEmpty || clientId.isEmpty) {
      throw Exception('Paramètres manquants pour déclencher SOS');
    }

    final alertData = {
      'bookingId': bookingId,
      'clientId': clientId,
      'driverId': driverId,
      'alertType': 'sos',
      'location': {
        'lat': location.latitude,
        'lng': location.longitude,
      },
      'timestamp': FieldValue.serverTimestamp(),
      'status': 'active',
      'severity': 'critical',
      'notifiedContacts': [],
      'notifiedAdmin': false,
      'resolvedAt': null,
    };

    try {
      final alertRef = await _firestore.collection('securityAlerts').add(alertData);
      final alertId = alertRef.id;

      // Notifier les contacts d'urgence en parallèle
      await Future.wait([
        _notifyEmergencyContacts(clientId, location, bookingId, alertId),
        _notifyAdmin(alertId, bookingId, clientId, location),
        _logSecurityEvent(bookingId, 'sos_triggered', {'alertId': alertId}),
      ]);

      debugPrint('🚨 Alerte SOS déclenchée: $alertId');
      return alertId;
    } catch (error) {
      debugPrint('❌ Erreur déclenchement SOS: $error');
      rethrow;
    }
  }

  /// Notifie les contacts d'urgence du client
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
      final emergencyContacts = (clientData?['emergencyContacts'] as List?) ?? [];
      
      if (emergencyContacts.isEmpty) {
        debugPrint('⚠️ Aucun contact d\'urgence trouvé pour le client');
        return;
      }

      final locationUrl = 'https://www.google.com/maps?q=${location.latitude},${location.longitude}';
      final message = '🚨 ALERTE URGENCE - ${clientData?['firstName'] ?? 'Client'} Dreba\n\n'
          'Position: $locationUrl\n'
          'Réservation: $bookingId\n'
          'Code alerte: $alertId\n\n'
          'Si vous ne recevez pas de nouvelles dans 10 minutes, contactez les secours.';

      // Enregistrer les notifications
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

          debugPrint('📱 Alerte envoyée à ${contact['name']} (${contact['phone']})');
        } catch (error) {
          debugPrint('❌ Erreur notification ${contact['phone']}: $error');
        }
      }

      // Mettre à jour l'alerte avec les contacts notifiés
      await _firestore.collection('securityAlerts').doc(alertId).update({
        'notifiedContacts': emergencyContacts.map((c) => {
              'name': c['name'] ?? 'Contact',
              'phone': c['phone'] ?? '',
              'notifiedAt': FieldValue.serverTimestamp(),
            }).toList(),
      });
    } catch (error) {
      debugPrint('❌ Erreur notification contacts d\'urgence: $error');
    }
  }

  /// Notifie l'admin de l'alerte
  Future<void> _notifyAdmin(
    String alertId,
    String bookingId,
    String clientId,
    Position location,
  ) async {
    try {
      await _firestore.collection('adminNotifications').add({
        'type': 'security_alert',
        'title': '🚨 ALERTE SOS',
        'message': 'Alerte SOS déclenchée - Réservation $bookingId',
        'alertId': alertId,
        'bookingId': bookingId,
        'clientId': clientId,
        'location': {
          'lat': location.latitude,
          'lng': location.longitude,
        },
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
        'expectedRoute': expectedRoute.take(10).toList(), // Limiter la taille
        'timestamp': FieldValue.serverTimestamp(),
        'status': 'active',
        'severity': 'medium',
      });

      await _logSecurityEvent(bookingId, 'route_deviation', {
        'deviationMeters': deviation.round(),
      });
    }
  }

  /// Calcule la déviation en mètres depuis la route attendue
  double _calculateDeviation(Position currentLocation, List<Map<String, dynamic>> expectedRoute) {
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

  /// Vérifie les arrêts prolongés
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

  /// Vérifie la vitesse excessive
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

  /// Vérifie si la course dépasse la durée estimée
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

  /// Résout une alerte de sécurité
  Future<void> resolveAlert({
    required String alertId,
    String resolutionReason = 'Résolu par le client',
  }) async {
    try {
      await _firestore.collection('securityAlerts').doc(alertId).update({
        'status': 'resolved',
        'resolvedAt': FieldValue.serverTimestamp(),
        'resolutionReason': resolutionReason,
      });
    } catch (error) {
      debugPrint('❌ Erreur résolution alerte: $error');
    }
  }

  /// Enregistre un événement de sécurité dans les logs
  Future<void> _logSecurityEvent(
    String bookingId,
    String eventType,
    Map<String, dynamic> details,
  ) async {
    try {
      await _firestore.collection('securityLogs').add({
        'bookingId': bookingId,
        'eventType': eventType,
        'details': details,
        'timestamp': FieldValue.serverTimestamp(),
      });
    } catch (error) {
      debugPrint('❌ Erreur log sécurité: $error');
    }
  }
}
