import 'package:flutter/foundation.dart' show kDebugMode, debugPrint;
import 'package:sentry_flutter/sentry_flutter.dart';

/// Monitoring métier Sentry (SOS, inscription, course active).
class SentryMonitoringService {
  SentryMonitoringService._();

  static const String _dsn = String.fromEnvironment('SENTRY_DSN', defaultValue: '');

  static bool get isEnabled => _dsn.isNotEmpty;

  static Future<void> trackEvent(
    String name, {
    Map<String, dynamic>? data,
    SentryLevel level = SentryLevel.info,
  }) async {
    if (!isEnabled) {
      if (kDebugMode) {
        debugPrint('[SentryMonitoring] $name ${data ?? {}}');
      }
      return;
    }
    try {
      await Sentry.captureMessage(
        name,
        level: level,
        withScope: (scope) {
          scope.setTag('dreba_event', name);
          data?.forEach((key, value) {
            if (value != null) scope.setExtra(key, value);
          });
        },
      );
    } catch (e) {
      debugPrint('SentryMonitoringService trackEvent: $e');
    }
  }

  static Future<void> trackError(
    String flow,
    Object error, {
    StackTrace? stackTrace,
    Map<String, dynamic>? context,
  }) async {
    if (!isEnabled) {
      debugPrint('[SentryMonitoring] ERROR $flow: $error');
      return;
    }
    try {
      await Sentry.captureException(
        error,
        stackTrace: stackTrace,
        withScope: (scope) {
          scope.setTag('dreba_flow', flow);
          context?.forEach((key, value) {
            if (value != null) scope.setExtra(key, value);
          });
        },
      );
    } catch (e) {
      debugPrint('SentryMonitoringService trackError: $e');
    }
  }

  static Future<void> sosTriggered({
    required String bookingId,
    required String triggeredBy,
    required String actorId,
  }) =>
      trackEvent(
        'sos_triggered',
        data: {
          'bookingId': bookingId,
          'triggeredBy': triggeredBy,
          'actorId': actorId,
        },
        level: SentryLevel.warning,
      );

  static Future<void> registrationCompleted({
    required String role,
    required String userId,
  }) =>
      trackEvent(
        'registration_completed',
        data: {'role': role, 'userId': userId},
      );

  static Future<void> activeRideOpened({
    required String bookingId,
    required String role,
    String? rideStatus,
  }) =>
      trackEvent(
        'active_ride_opened',
        data: {
          'bookingId': bookingId,
          'role': role,
          if (rideStatus != null) 'rideStatus': rideStatus,
        },
      );
}
