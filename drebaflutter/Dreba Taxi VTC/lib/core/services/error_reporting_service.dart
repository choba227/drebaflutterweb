import 'package:flutter/foundation.dart'
    show kDebugMode, debugPrint, defaultTargetPlatform, TargetPlatform, FlutterErrorDetails, kIsWeb;
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:package_info_plus/package_info_plus.dart';

/// Remonte crashes et erreurs vers Firestore pour consultation dans l'admin.
/// Collection : `appErrorReports`. Throttle 5 min par signature pour éviter le spam.
class ErrorReportingService {
  static const String _collection = 'appErrorReports';
  static const Duration _throttle = Duration(minutes: 5);
  static final Map<String, DateTime> _lastSentBySignature = {};
  static String _appVersion = '';
  static String _platform = '';

  /// À appeler après Firebase.initializeApp() (optionnel, pour version + plateforme).
  static Future<void> initialize() async {
    try {
      final info = await PackageInfo.fromPlatform();
      _appVersion = '${info.version}+${info.buildNumber}';
    } catch (_) {
      _appVersion = '?';
    }
    _platform = _platformName();
  }

  static String _platformName() {
    if (kIsWeb) return 'web';
    final platform = defaultTargetPlatform;
    if (platform == TargetPlatform.android) return 'android';
    if (platform == TargetPlatform.iOS) return 'ios';
    if (platform == TargetPlatform.windows) return 'windows';
    if (platform == TargetPlatform.macOS) return 'macos';
    if (platform == TargetPlatform.linux) return 'linux';
    if (platform == TargetPlatform.fuchsia) return 'fuchsia';
    return 'unknown';
  }

  /// Remonte une erreur Flutter (FlutterError.onError).
  static void reportFlutterError(FlutterErrorDetails details) {
    _report(
      type: 'flutter_error',
      severity: 'high',
      source: 'flutter_framework',
      message: details.exceptionAsString(),
      stackTrace: details.stack?.toString(),
    );
  }

  /// Remonte une erreur non capturée (PlatformDispatcher.onError).
  static void reportUncaughtError(Object error, StackTrace? stack) {
    _report(
      type: 'crash',
      severity: 'critical',
      source: 'platform_dispatcher',
      message: error.toString(),
      stackTrace: stack?.toString(),
    );
  }

  /// Remonte une erreur ou bug métier (appel manuel).
  static void reportError(String message, {String? stackTrace, String? userId}) {
    _report(
      type: 'error',
      severity: 'medium',
      source: 'business_logic',
      message: message,
      stackTrace: stackTrace,
      userId: userId,
    );
  }

  /// Remonte automatiquement un malfonctionnement fonctionnel détecté côté UI/service.
  static void reportFeatureIssue({
    required String feature,
    required String message,
    String severity = 'medium',
    String source = 'ui_feedback',
    String? stackTrace,
    String? userId,
    Map<String, dynamic>? metadata,
  }) {
    _report(
      type: 'feature_issue',
      severity: severity,
      source: source,
      feature: feature,
      message: message,
      stackTrace: stackTrace,
      userId: userId,
      metadata: metadata,
    );
  }

  static void _report({
    required String type,
    required String severity,
    required String source,
    required String message,
    String? stackTrace,
    String? feature,
    String? userId,
    Map<String, dynamic>? metadata,
  }) {
    if (kDebugMode) {
      debugPrint('ErrorReportingService: $type - $message');
    }
    final signature = _signature(type, severity, source, feature, message, stackTrace);
    final now = DateTime.now();
    final lastSentAt = _lastSentBySignature[signature];
    if (lastSentAt != null && now.difference(lastSentAt) < _throttle) {
      return;
    }
    _lastSentBySignature[signature] = now;

    _sendToFirestore(
      type: type,
      severity: severity,
      source: source,
      feature: feature,
      message: message,
      stackTrace: stackTrace,
      userId: userId,
      metadata: metadata,
      signature: signature,
    );
  }

  static String _signature(
    String type,
    String severity,
    String source,
    String? feature,
    String message,
    String? stack,
  ) {
    final firstLine = message.split('\n').first.trim();
    final stackFirst = stack?.split('\n').where((l) => l.trim().isNotEmpty).take(2).join(' ') ?? '';
    final featureSafe = (feature ?? '').trim();
    return '$type|$severity|$source|$featureSafe|$firstLine|$stackFirst';
  }

  static Future<void> _sendToFirestore({
    required String type,
    required String severity,
    required String source,
    String? feature,
    required String message,
    String? stackTrace,
    String? userId,
    Map<String, dynamic>? metadata,
    String? signature,
  }) async {
    try {
      final ref = FirebaseFirestore.instance.collection(_collection);
      final docRef = await ref.add({
        'type': type,
        'severity': severity,
        'source': source,
        if (feature != null && feature.isNotEmpty) 'feature': feature,
        'message': message.length > 2000 ? '${message.substring(0, 2000)}...' : message,
        if (stackTrace != null) 'stackTrace': stackTrace.length > 8000 ? '${stackTrace.substring(0, 8000)}...' : stackTrace,
        if (userId != null && userId.isNotEmpty) 'userId': userId,
        if (metadata != null && metadata.isNotEmpty) 'metadata': metadata,
        if (signature != null && signature.isNotEmpty) 'signature': signature,
        'appVersion': _appVersion.isNotEmpty ? _appVersion : '?',
        'platform': _platform,
        'status': 'open',
        'actionRequired': severity == 'critical' || severity == 'high',
        'createdAt': FieldValue.serverTimestamp(),
      });

      if (severity == 'critical' || severity == 'high') {
        await _notifyAdmin(
          reportId: docRef.id,
          type: type,
          severity: severity,
          message: message,
          feature: feature,
        );
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('ErrorReportingService: failed to send to Firestore: $e');
      }
    }
  }

  static Future<void> _notifyAdmin({
    required String reportId,
    required String type,
    required String severity,
    required String message,
    String? feature,
  }) async {
    try {
      final shortMessage = message.length > 140 ? '${message.substring(0, 140)}...' : message;
      final label = severity == 'critical' ? 'CRITIQUE' : 'IMPORTANT';
      await FirebaseFirestore.instance.collection('adminNotifications').add({
        'type': 'app_feedback',
        'title': 'Bug app $label',
        'message': '[${type.toUpperCase()}] $shortMessage',
        'priority': severity == 'critical' ? 'critical' : 'high',
        'severity': severity,
        'reportId': reportId,
        if (feature != null && feature.isNotEmpty) 'feature': feature,
        'createdAt': FieldValue.serverTimestamp(),
        'read': false,
      });
    } catch (e) {
      if (kDebugMode) {
        debugPrint('ErrorReportingService: failed to notify admin: $e');
      }
    }
  }
}
