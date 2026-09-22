import 'dart:async';
import 'dart:typed_data';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart' show Color;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter/foundation.dart' show kIsWeb, debugPrint;

import '../config/firebase_initializer.dart';
import '../models/booking_model.dart';
import '../theme/app_theme.dart';
import 'firestore_service.dart';
import 'app_analytics_service.dart';
import 'session_service.dart';
import '../utils/booking_navigation_helper.dart';
import '../routing/app_router.dart';

const String _kNotificationChannelId =
    'dreba_vtc_channel_v2'; // v2 : heads-up + son custom + vibration
const String _kAndroidNotificationSound = 'dreba_notification';

bool _isUrgentNotificationType(String? type, {String? urgency}) {
  // Les messages de chat ne sont jamais « urgent » (évite heads-up agressifs).
  if (type == 'ride_chat' || type == 'support_chat') return false;
  if (urgency == 'critical' || urgency == 'high') return true;
  const urgent = {
    'new_booking',
    'driver_arrived',
    'driver_en_route',
    'ride_started',
    'arrived_destination',
    'booking_update',
    'alert',
    'announcement',
  };
  return urgent.contains(type);
}

Int64List _vibrationPattern({required bool urgent}) {
  if (urgent) {
    return Int64List.fromList([0, 400, 200, 400, 200, 400]);
  }
  return Int64List.fromList([0, 250, 250, 250]);
}

@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  // Initialiser Firebase dans l'isolat background.
  try {
    await initializeFirebaseApp();
  } catch (e) {
    debugPrint('NotificationService background init error: $e');
  }

  // En arrière-plan/terminée, Android/iOS affiche déjà le "notification payload".
  // Fallback : pour les messages data-only, afficher une notification locale.
  if (message.notification != null) return;

  const String channelId = _kNotificationChannelId;
  const String channelName = 'Taxi DREBA';
  const String channelDescription =
      'Notifications Taxi DREBA – courses, réservations, portefeuille';
  const AndroidNotificationChannel backgroundChannel =
      AndroidNotificationChannel(
        channelId,
        channelName,
        description: channelDescription,
        importance: Importance.max,
        playSound: true,
        enableVibration: true,
        showBadge: true,
        sound: RawResourceAndroidNotificationSound(_kAndroidNotificationSound),
      );

  final localNotifications = FlutterLocalNotificationsPlugin();

  try {
    const InitializationSettings initSettings = InitializationSettings(
      android: AndroidInitializationSettings('@drawable/ic_notification'),
      iOS: DarwinInitializationSettings(),
    );
    await localNotifications.initialize(settings: initSettings);

    final androidPlatform = localNotifications
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    await androidPlatform?.createNotificationChannel(backgroundChannel);

    final type = message.data['type']?.toString() ?? 'notification';
    final urgency = message.data['urgency']?.toString();
    final urgent = _isUrgentNotificationType(type, urgency: urgency);
    final bookingId = message.data['bookingId']?.toString() ?? '';
    final screen = message.data['screen']?.toString().trim() ?? '';
    final titleFromData = message.data['title']?.toString().trim();
    final bodyFromData = message.data['body']?.toString().trim();
    final payload = '$type|$bookingId|$screen';

    await localNotifications.show(
      id:
          message.messageId?.hashCode ??
          (DateTime.now().millisecondsSinceEpoch % 100000),
      title: (titleFromData != null && titleFromData.isNotEmpty)
          ? titleFromData
          : 'Taxi DREBA',
      body: (bodyFromData != null && bodyFromData.isNotEmpty)
          ? bodyFromData
          : 'Nouvelle notification',
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          channelId,
          channelName,
          channelDescription: channelDescription,
          importance: Importance.max,
          priority: Priority.max,
          category: urgent
              ? AndroidNotificationCategory.transport
              : AndroidNotificationCategory.message,
          visibility: NotificationVisibility.public,
          icon: '@drawable/ic_notification',
          color: const Color(0xFFEDAE10),
          playSound: true,
          enableVibration: true,
          vibrationPattern: _vibrationPattern(urgent: urgent),
          sound: RawResourceAndroidNotificationSound(
            _kAndroidNotificationSound,
          ),
        ),
        iOS: const DarwinNotificationDetails(
          presentAlert: true,
          presentBadge: true,
          presentSound: true,
          subtitle: 'Taxi DREBA',
        ),
      ),
      payload: payload,
    );
  } catch (e) {
    debugPrint('NotificationService background handler error: $e');
  }
}

/// Détails de notification avec thème Dréba (titre, corps, couleurs, canal).
NotificationDetails _drebaNotificationDetails({
  required String title,
  required String body,
  bool urgent = true,
}) {
  return NotificationDetails(
    android: AndroidNotificationDetails(
      _kNotificationChannelId,
      'Taxi DREBA',
      channelDescription:
          'Notifications Taxi DREBA – courses, réservations, portefeuille',
      importance: urgent ? Importance.max : Importance.defaultImportance,
      priority: urgent ? Priority.max : Priority.defaultPriority,
      category: urgent
          ? AndroidNotificationCategory.transport
          : AndroidNotificationCategory.message,
      visibility: NotificationVisibility.public,
      icon: '@drawable/ic_notification',
      color: Color(AppTheme.accentGold.toARGB32()),
      playSound: true,
      enableVibration: urgent,
      vibrationPattern: _vibrationPattern(urgent: urgent),
      sound: urgent
          ? const RawResourceAndroidNotificationSound(_kAndroidNotificationSound)
          : null,
      ticker: title,
      // Ne pas épingler : les toasts/notifs course doivent disparaître.
      ongoing: false,
      autoCancel: true,
      styleInformation: BigTextStyleInformation(
        body,
        contentTitle: title,
        summaryText: 'Dréba Taxi VTC',
      ),
    ),
    iOS: DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: urgent,
      subtitle: 'Dréba Taxi VTC',
      interruptionLevel: urgent
          ? InterruptionLevel.timeSensitive
          : InterruptionLevel.active,
    ),
  );
}

class NotificationService {
  static const String _channelId = _kNotificationChannelId;
  static const String _channelName = 'Taxi DREBA';
  static const String _channelDescription =
      'Notifications Taxi DREBA – courses, réservations, portefeuille';
  static const AndroidNotificationChannel _androidChannel =
      AndroidNotificationChannel(
        _channelId,
        _channelName,
        description: _channelDescription,
        importance: Importance.max,
        playSound: true,
        sound: RawResourceAndroidNotificationSound(_kAndroidNotificationSound),
        enableVibration: true,
        showBadge: true,
      );

  static final FlutterLocalNotificationsPlugin _localNotifications =
      FlutterLocalNotificationsPlugin();
  static final FirebaseMessaging _firebaseMessaging =
      FirebaseMessaging.instance;
  static bool _initialized = false;
  static bool _messageListenersBound = false;
  static bool _tokenRefreshListenerBound = false;
  static bool _backgroundHandlerRegistered = false;
  static bool _androidChannelCreated = false;
  static String? _lastDriverId;
  static String? _lastClientPhoneE164;
  static String? _lastClientId;
  static DateTime? _lastNavigationAt;
  static String? _lastNavigationFingerprint;

  static bool _shouldSkipDuplicateNavigation({
    required String fingerprint,
    Duration window = const Duration(milliseconds: 1200),
  }) {
    final now = DateTime.now();
    final lastAt = _lastNavigationAt;
    final lastFingerprint = _lastNavigationFingerprint;
    if (lastAt != null &&
        lastFingerprint == fingerprint &&
        now.difference(lastAt) <= window) {
      return true;
    }
    _lastNavigationAt = now;
    _lastNavigationFingerprint = fingerprint;
    return false;
  }

  static Future<void> initialize({bool requestPermission = true}) async {
    // Skip on web - notifications not fully supported
    if (kIsWeb) {
      debugPrint('NotificationService: Skipping initialization on web');
      return;
    }

    if (_initialized) {
      if (requestPermission) {
        await requestNotificationPermission();
      }
      return;
    }

    try {
      if (!_backgroundHandlerRegistered) {
        FirebaseMessaging.onBackgroundMessage(
          firebaseMessagingBackgroundHandler,
        );
        _backgroundHandlerRegistered = true;
      }

      // Initialize local notifications
      const AndroidInitializationSettings androidSettings =
          AndroidInitializationSettings('@drawable/ic_notification');
      const DarwinInitializationSettings iosSettings =
          DarwinInitializationSettings();

      const InitializationSettings initSettings = InitializationSettings(
        android: androidSettings,
        iOS: iosSettings,
      );

      await _localNotifications.initialize(
        settings: initSettings,
        onDidReceiveNotificationResponse: _onNotificationTapped,
      );

      if (!_androidChannelCreated) {
        final androidPlatform = _localNotifications
            .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin
            >();
        await androidPlatform?.createNotificationChannel(_androidChannel);
        await androidPlatform?.requestNotificationsPermission();
        _androidChannelCreated = true;
      }

      if (!_messageListenersBound) {
        // Listen to foreground messages
        FirebaseMessaging.onMessage.listen(_handleForegroundMessage);

        // Handle notification tap (app was in background)
        FirebaseMessaging.onMessageOpenedApp.listen(_handleMessageOpenedApp);
        _messageListenersBound = true;
      }

      // Vérifier si l'app a été ouverte via une notification (app était fermée)
      final initialMessage = await _firebaseMessaging.getInitialMessage();
      if (initialMessage != null) {
        Future.delayed(const Duration(milliseconds: 500), () {
          _navigateFromNotification(initialMessage);
        });
      }

      _initialized = true;
      if (requestPermission) {
        await requestNotificationPermission();
      }
    } catch (e) {
      debugPrint('NotificationService initialization error: $e');
      // Don't throw - allow app to continue
    }
  }

  static Future<bool> requestNotificationPermission() async {
    if (kIsWeb) return false;
    try {
      final settings = await _firebaseMessaging.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );
      final authorized =
          settings.authorizationStatus == AuthorizationStatus.authorized ||
          settings.authorizationStatus == AuthorizationStatus.provisional;
      if (!authorized) return false;

      final androidPlatform = _localNotifications
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      await androidPlatform?.requestNotificationsPermission();

      // Get FCM token (ne pas logger le token en production - données sensibles)
      await _firebaseMessaging.getToken();

      if (!_tokenRefreshListenerBound) {
        // Écouter le rafraîchissement du token
        _firebaseMessaging.onTokenRefresh.listen((token) async {
          try {
            if (_lastDriverId != null && _lastDriverId!.isNotEmpty) {
              await FirestoreService().updateDriverFcmToken(
                _lastDriverId!,
                token,
              );
            }
            if (_lastClientPhoneE164 != null &&
                _lastClientPhoneE164!.isNotEmpty) {
              await FirestoreService().updateClientFcmToken(
                _lastClientPhoneE164!,
                token,
                clientId: _lastClientId,
              );
            }
          } catch (e) {
            debugPrint('NotificationService token refresh sync error: $e');
          }
        });
        _tokenRefreshListenerBound = true;
      }
      return true;
    } catch (e) {
      debugPrint('NotificationService request permission error: $e');
      return false;
    }
  }

  static void _onNotificationTapped(NotificationResponse response) {
    if (response.payload == null || response.payload!.isEmpty) return;
    final raw = response.payload!.trim();
    late final String type;
    late final String bookingId;
    String? screen;
    if (raw.contains('|')) {
      final parts = raw.split('|');
      type = parts.isNotEmpty && parts[0].trim().isNotEmpty
          ? parts[0].trim()
          : 'new_booking';
      bookingId = parts.length > 1 ? parts[1].trim() : '';
      screen = parts.length > 2 && parts[2].trim().isNotEmpty
          ? parts[2].trim()
          : null;
    } else {
      // Compatibilité payloads historiques `type:bookingId`.
      final parts = raw.split(':');
      type = parts.isNotEmpty && parts[0].trim().isNotEmpty
          ? parts[0].trim()
          : 'new_booking';
      bookingId = parts.length > 1 ? parts.sublist(1).join(':').trim() : '';
    }
    _navigateFromPayload(
      type,
      bookingId,
      screen: screen,
      source: 'local_notification_tap',
    );
  }

  /// Point d'entrée commun pour clics in-app (cloche) et push.
  static Future<void> handleInAppNotificationTap({
    String? type,
    String? bookingId,
    String? screen,
    String source = 'in_app_bell',
  }) async {
    final resolvedType = (type ?? '').trim().isEmpty
        ? 'booking_update'
        : type!.trim();
    final resolvedBookingId = (bookingId ?? '').trim();
    await _navigateFromPayload(
      resolvedType,
      resolvedBookingId,
      screen: screen,
      source: source,
    );
  }

  static Future<void> _safeLogEvent({
    required String name,
    Map<String, Object>? parameters,
  }) async {
    try {
      await AppAnalyticsService.logEvent(name: name, parameters: parameters);
    } catch (_) {}
  }

  static void _goTracked({
    required String route,
    required String type,
    required String source,
    required bool isFallback,
    String? bookingId,
    String? screen,
  }) {
    AppRouter.router.go(route);
    unawaited(
      _safeLogEvent(
        name: isFallback
            ? 'notification_route_fallback'
            : 'notification_route_success',
        parameters: {
          'type': type,
          'route': route,
          'source': source,
          if (bookingId != null && bookingId.isNotEmpty)
            'booking_id': bookingId,
          if (screen != null && screen.isNotEmpty) 'screen': screen,
        },
      ),
    );
  }

  static String _defaultRouteForNotificationType({
    required String type,
    required bool isDriver,
    required bool isClient,
  }) {
    final t = type.trim().toLowerCase();
    if (isClient) {
      // Client normalizeTabIndex : tab=2 → portefeuille, tab=3 → historique.
      switch (t) {
        case 'recharge_status':
        case 'recharge_approved':
        case 'recharge_rejected':
        case 'wallet_update':
        case 'payment_update':
        case 'payment_confirmed':
        case 'payment_dispute':
        case 'dispute_resolved':
        case 'ride_dispute':
          return '/client-dashboard?tab=2';
        case 'bookings':
        case 'history':
          return '/client-dashboard?tab=3';
        case 'promo':
        case 'favorite_driver_online':
        case 'account_blocked':
        case 'announcement':
        case 'info':
        case 'alert':
        case 'admin_message':
          return '/client-dashboard?tab=0';
        case 'support_chat':
          return '/support';
        default:
          return '/client-dashboard?tab=0';
      }
    }
    if (isDriver) {
      // Driver normalizeTabIndex : tab=2 → Finances, tab=3 → Activité.
      switch (t) {
        case 'new_booking':
          return '/driver-dashboard?tab=1';
        case 'withdrawal_status':
        case 'withdrawal_approved':
        case 'withdrawal_rejected':
        case 'withdrawal_update':
        case 'recharge_approved':
        case 'recharge_rejected':
        case 'recharge_status':
        case 'finance_update':
        case 'wallet_update':
        case 'payment_dispute':
        case 'dispute_resolved':
        case 'payment_confirmed':
          return '/driver-dashboard?tab=2';
        case 'history':
          return '/driver-dashboard?tab=3';
        case 'account_blocked':
        case 'cancellation_warning':
        case 'announcement':
        case 'info':
        case 'alert':
        case 'admin_message':
        case 'promo':
          return '/driver-dashboard?tab=0';
        case 'support_chat':
          return '/support';
        default:
          return '/driver-dashboard?tab=1';
      }
    }
    return '/welcome';
  }

  static String? _routeFromScreenHint({
    required String screen,
    required bool isDriver,
    required bool isClient,
    required String bookingId,
  }) {
    final s = screen.trim().toLowerCase();
    if (s.isEmpty) return null;
    if (s == 'support' || s == 'support_chat' || s == 'chat_support') {
      return '/support';
    }
    if (isDriver) {
      switch (s) {
        case 'driver_requests':
        case 'driver_rides':
        case 'requests':
          return '/driver-dashboard?tab=1';
        case 'driver_wallet':
        case 'driver_finances':
        case 'wallet':
          return '/driver-dashboard?tab=2';
        case 'driver_history':
        case 'history':
          return '/driver-dashboard?tab=3';
        case 'driver_home':
        case 'home':
          return '/driver-dashboard?tab=0';
        case 'driver_active_ride':
        case 'driver_trip':
        case 'active_ride':
          return bookingId.isNotEmpty ? '/driver-active-ride/$bookingId' : null;
      }
    }
    if (isClient) {
      switch (s) {
        case 'client_matching':
        case 'matching':
          return bookingId.isNotEmpty ? '/driver-selection/$bookingId' : null;
        case 'client_waiting':
        case 'waiting_driver':
          return bookingId.isNotEmpty
              ? '${BookingNavigationHelper.waitingDriverPrefix}/$bookingId'
              : null;
        case 'client_wallet':
        case 'wallet':
          return '/client-dashboard?tab=2';
        case 'client_bookings':
        case 'bookings':
        case 'history':
          return '/client-dashboard?tab=3';
        case 'client_home':
        case 'home':
          return '/client-dashboard?tab=0';
        case 'client_active_ride':
        case 'client_trip':
        case 'active_ride':
          return bookingId.isNotEmpty
              ? '${BookingNavigationHelper.activeRidePrefix}/$bookingId'
              : '/client-dashboard?tab=0';
      }
    }
    return null;
  }

  static void _handleMessageOpenedApp(RemoteMessage message) {
    _navigateFromNotification(message);
  }

  static void _navigateFromNotification(RemoteMessage message) {
    final type = (message.data['type'] as String?)?.trim().isNotEmpty == true
        ? (message.data['type'] as String).trim()
        : 'new_booking';
    final bookingId =
        (message.data['bookingId'] ??
                message.data['booking_id'] ??
                message.data['booking'] ??
                message.data['id'] ??
                '')
            .toString()
            .trim();
    final screen =
        (message.data['screen'] ??
                message.data['target'] ??
                message.data['route'] ??
                '')
            .toString()
            .trim();
    _navigateFromPayload(
      type,
      bookingId,
      screen: screen,
      source: 'push_opened_app',
    );
  }

  /// Types de notification supportés (backend peut envoyer) :
  /// - new_booking / booking_update : course
  /// - ride_reminder : rappel avant l’heure de course
  /// - driver_arriving : « Votre chauffeur arrive »
  /// - promo : promos / offres (ouvrir dashboard ou écran dédié)
  /// Le champ [screen] dans data permet une redirection directe (ex. client_active_ride).
  static Future<void> _navigateFromPayload(
    String type,
    String bookingId, {
    String? screen,
    String source = 'unknown',
  }) async {
    try {
      unawaited(
        _safeLogEvent(
          name: 'notification_opened',
          parameters: {
            'type': type,
            'source': source,
            if (bookingId.isNotEmpty) 'booking_id': bookingId,
            if (screen != null && screen.trim().isNotEmpty)
              'screen': screen.trim(),
          },
        ),
      );
      final driverId = await SessionService.getDriverId();
      final clientPhone = await SessionService.getClientPhoneE164();
      final isDriver = driverId != null && driverId.isNotEmpty;
      final isClient = clientPhone != null && clientPhone.isNotEmpty;
      final s = (screen ?? '').trim().toLowerCase();
      final fingerprint = '$source|$type|$bookingId|$s';
      if (_shouldSkipDuplicateNavigation(fingerprint: fingerprint)) {
        unawaited(
          _safeLogEvent(
            name: 'notification_route_duplicate_skipped',
            parameters: {
              'type': type,
              'source': source,
              if (bookingId.isNotEmpty) 'booking_id': bookingId,
              if (s.isNotEmpty) 'screen': s,
            },
          ),
        );
        return;
      }

      if (type == 'support_chat' ||
          s == 'support' ||
          s == 'support_chat' ||
          s == 'chat_support') {
        _goTracked(
          route: '/support',
          type: type,
          source: source,
          isFallback: false,
          bookingId: bookingId,
          screen: screen,
        );
        return;
      }

      if (bookingId.isNotEmpty) {
        if (type == 'ride_chat' && bookingId.isNotEmpty) {
          if (isDriver) {
            _goTracked(
              route: '/driver-active-ride/$bookingId',
              type: type,
              source: source,
              isFallback: false,
              bookingId: bookingId,
              screen: screen,
            );
            return;
          }
          if (isClient) {
            final route = await BookingNavigationHelper.clientRouteForBookingId(
              bookingId,
            );
            _goTracked(
              route: route,
              type: type,
              source: source,
              isFallback: false,
              bookingId: bookingId,
              screen: screen,
            );
            return;
          }
        }

        // Mode "direct" (recommandé) : si le backend fournit `screen/target/route`,
        // on redirige sans lire Firestore → plus rapide et plus fiable.
        if (s.isNotEmpty) {
          if (isDriver) {
            switch (s) {
              case 'driver_requests':
              case 'driver_rides':
              case 'requests':
                _goTracked(
                  route: '/driver-dashboard?tab=1',
                  type: type,
                  source: source,
                  isFallback: false,
                  bookingId: bookingId,
                  screen: screen,
                );
                return;
              case 'driver_active_ride':
              case 'driver_trip':
              case 'active_ride':
                _goTracked(
                  route: '/driver-active-ride/$bookingId',
                  type: type,
                  source: source,
                  isFallback: false,
                  bookingId: bookingId,
                  screen: screen,
                );
                return;
              case 'driver_wallet':
              case 'driver_finances':
              case 'wallet':
                _goTracked(
                  route: '/driver-dashboard?tab=2',
                  type: type,
                  source: source,
                  isFallback: false,
                  bookingId: bookingId,
                  screen: screen,
                );
                return;
              case 'driver_history':
              case 'history':
                _goTracked(
                  route: '/driver-dashboard?tab=3',
                  type: type,
                  source: source,
                  isFallback: false,
                  bookingId: bookingId,
                  screen: screen,
                );
                return;
              case 'driver_home':
              case 'home':
                _goTracked(
                  route: '/driver-dashboard?tab=0',
                  type: type,
                  source: source,
                  isFallback: false,
                  bookingId: bookingId,
                  screen: screen,
                );
                return;
            }
          }
          if (isClient) {
            switch (s) {
              case 'client_matching':
              case 'matching':
                _goTracked(
                  route: '/driver-selection/$bookingId',
                  type: type,
                  source: source,
                  isFallback: false,
                  bookingId: bookingId,
                  screen: screen,
                );
                return;
              case 'client_waiting':
              case 'waiting_driver':
                _goTracked(
                  route:
                      '${BookingNavigationHelper.waitingDriverPrefix}/$bookingId',
                  type: type,
                  source: source,
                  isFallback: false,
                  bookingId: bookingId,
                  screen: screen,
                );
                return;
              case 'client_active_ride':
              case 'client_trip':
              case 'active_ride':
                final clientRoute =
                    await BookingNavigationHelper.clientRouteForBookingId(
                      bookingId,
                    );
                _goTracked(
                  route: clientRoute,
                  type: type,
                  source: source,
                  isFallback: false,
                  bookingId: bookingId,
                  screen: screen,
                );
                return;
              case 'client_wallet':
              case 'wallet':
                _goTracked(
                  route: '/client-dashboard?tab=2',
                  type: type,
                  source: source,
                  isFallback: false,
                  bookingId: bookingId,
                  screen: screen,
                );
                return;
              case 'client_bookings':
              case 'bookings':
              case 'history':
                _goTracked(
                  route: '/client-dashboard?tab=3',
                  type: type,
                  source: source,
                  isFallback: false,
                  bookingId: bookingId,
                  screen: screen,
                );
                return;
              case 'client_home':
              case 'home':
                _goTracked(
                  route: '/client-dashboard?tab=0',
                  type: type,
                  source: source,
                  isFallback: false,
                  bookingId: bookingId,
                  screen: screen,
                );
                return;
            }
          }
        }

        if (isDriver) {
          Booking? booking;
          try {
            booking = await FirestoreService().getBooking(bookingId);
          } catch (_) {
            booking = null;
          }

          final status = (booking?.status ?? '').trim();
          final bookingDriverId = (booking?.driverId ?? '').trim();

          // Logique "grandes apps taxi" côté chauffeur :
          // - Si la course est encore en attente (nouvelle demande), on ouvre l'onglet "Courses" (liste des demandes).
          // - Si la course est acceptée/en cours et assignée au chauffeur, on ouvre la course active.
          // - Sinon fallback dashboard.
          if (status == 'pending' || type == 'new_booking') {
            _goTracked(
              route: '/driver-dashboard?tab=1',
              type: type,
              source: source,
              isFallback: false,
              bookingId: bookingId,
              screen: screen,
            );
          } else if ((status == 'accepted' ||
                  status == 'in_progress' ||
                  status == 'arrived' ||
                  status == 'en_route' ||
                  status == 'departed') &&
              (bookingDriverId.isEmpty || bookingDriverId == driverId)) {
            _goTracked(
              route: '/driver-active-ride/$bookingId',
              type: type,
              source: source,
              isFallback: false,
              bookingId: bookingId,
              screen: screen,
            );
          } else if (status == 'completed' || status == 'cancelled') {
            _goTracked(
              route: '/driver-dashboard?tab=3',
              type: type,
              source: source,
              isFallback: false,
              bookingId: bookingId,
              screen: screen,
            );
          } else {
            _goTracked(
              route: '/driver-dashboard?tab=1',
              type: type,
              source: source,
              isFallback: true,
              bookingId: bookingId,
              screen: screen,
            );
          }
          return;
        }

        if (isClient) {
          Booking? booking;
          try {
            booking = await FirestoreService().getBooking(bookingId);
          } catch (_) {
            booking = null;
          }

          final status = (booking?.status ?? '').trim();
          if (status == 'pending') {
            _goTracked(
              route: '/driver-selection/$bookingId',
              type: type,
              source: source,
              isFallback: false,
              bookingId: bookingId,
              screen: screen,
            );
          } else if (status == 'accepted' || status == 'in_progress') {
            final route = await BookingNavigationHelper.clientRouteForBookingId(
              bookingId,
            );
            _goTracked(
              route: route,
              type: type,
              source: source,
              isFallback: false,
              bookingId: bookingId,
              screen: screen,
            );
          } else if (status == 'completed' || status == 'cancelled') {
            // Retour vers l'historique/réservations du client.
            _goTracked(
              route: '/client-dashboard?tab=3',
              type: type,
              source: source,
              isFallback: false,
              bookingId: bookingId,
              screen: screen,
            );
          } else {
            // Fallback si statut inconnu : on suit le "type" de notification.
            if (type == 'booking_update') {
              final route =
                  await BookingNavigationHelper.clientRouteForBookingId(
                    bookingId,
                  );
              _goTracked(
                route: route,
                type: type,
                source: source,
                isFallback: true,
                bookingId: bookingId,
                screen: screen,
              );
            } else {
              _goTracked(
                route: _defaultRouteForNotificationType(
                  type: type,
                  isDriver: isDriver,
                  isClient: isClient,
                ),
                type: type,
                source: source,
                isFallback: true,
                bookingId: bookingId,
                screen: screen,
              );
            }
          }
          return;
        }

        // Aucun session trouvée : fallback vers l'accueil.
        _goTracked(
          route: '/welcome',
          type: type,
          source: source,
          isFallback: true,
          bookingId: bookingId,
          screen: screen,
        );
        return;
      }
      if (s.isNotEmpty) {
        final hintedRoute = _routeFromScreenHint(
          screen: s,
          isDriver: isDriver,
          isClient: isClient,
          bookingId: bookingId,
        );
        if (hintedRoute != null && hintedRoute.isNotEmpty) {
          _goTracked(
            route: hintedRoute,
            type: type,
            source: source,
            isFallback: false,
            bookingId: bookingId,
            screen: s,
          );
          return;
        }
      }
      _goTracked(
        route: _defaultRouteForNotificationType(
          type: type,
          isDriver: isDriver,
          isClient: isClient,
        ),
        type: type,
        source: source,
        isFallback: true,
        bookingId: bookingId,
        screen: screen,
      );
    } catch (e) {
      debugPrint('NotificationService navigate error: $e');
      unawaited(
        _safeLogEvent(
          name: 'notification_route_error',
          parameters: {
            'type': type,
            'source': source,
            if (bookingId.isNotEmpty) 'booking_id': bookingId,
          },
        ),
      );
    }
  }

  static Future<void> _handleForegroundMessage(RemoteMessage message) async {
    final type = message.data['type'] as String? ?? 'new_booking';
    final urgency = message.data['urgency'] as String?;
    final urgent = _isUrgentNotificationType(type, urgency: urgency);
    final bookingId = message.data['bookingId'] as String? ?? '';
    final screen = (message.data['screen'] as String?)?.trim() ?? '';
    final payload = '$type|$bookingId|$screen';
    final title =
        message.notification?.title?.trim() ??
        (message.data['title'] as String?)?.trim() ??
        'Taxi DREBA';
    final body =
        message.notification?.body?.trim() ??
        (message.data['body'] as String?)?.trim() ??
        'Nouvelle notification';
    final id = message.messageId?.hashCode ?? message.hashCode;

    // Le canal local joue déjà le son heads-up — pas de 2e lecture via SoundService
    // (évite le double bip quand l’app chauffeur est au premier plan).
    await _localNotifications.show(
      id: id & 0x7FFFFFFF,
      title: title,
      body: body,
      notificationDetails: _drebaNotificationDetails(
        title: title,
        body: body,
        urgent: urgent,
      ),
      payload: payload,
    );
  }

  /// Récupère le token FCM (null si non disponible ou sur web).
  static Future<String?> getToken() async {
    if (kIsWeb) return null;
    try {
      return await _firebaseMessaging.getToken();
    } catch (e) {
      debugPrint('NotificationService getToken error: $e');
      return null;
    }
  }

  /// Enregistre le token FCM du chauffeur dans Firestore pour recevoir les push.
  static Future<void> saveTokenToDriver(String driverId) async {
    if (kIsWeb) return;
    _lastDriverId = driverId;
    try {
      final token = await _ensureFcmToken();
      if (token != null && token.isNotEmpty) {
        await FirestoreService().updateDriverFcmToken(driverId, token);
        debugPrint('FCM token saved for driver');
      }
    } catch (e) {
      debugPrint('NotificationService saveTokenToDriver error: $e');
    }
  }

  /// Enregistre le token FCM du client dans Firestore pour recevoir les push.
  static Future<void> saveTokenToClient(
    String clientPhoneE164, {
    String? clientId,
  }) async {
    if (kIsWeb) return;
    _lastClientPhoneE164 = clientPhoneE164;
    _lastClientId = clientId;
    try {
      final token = await _ensureFcmToken();
      if (token != null && token.isNotEmpty) {
        await FirestoreService().updateClientFcmToken(
          clientPhoneE164,
          token,
          clientId: clientId,
        );
        debugPrint('FCM token saved for client');
      }
    } catch (e) {
      debugPrint('NotificationService saveTokenToClient error: $e');
    }
  }

  static Future<void> showLocalNotification({
    required String title,
    required String body,
    String? payload,
    bool urgent = true,
  }) async {
    await _localNotifications.show(
      id: DateTime.now().millisecondsSinceEpoch % 100000,
      title: title,
      body: body,
      notificationDetails: _drebaNotificationDetails(
        title: title,
        body: body,
        urgent: urgent,
      ),
      payload: payload,
    );
  }

  static Future<String?> _ensureFcmToken() async {
    var token = await getToken();
    if (token != null && token.isNotEmpty) return token;

    final granted = await requestNotificationPermission();
    if (!granted) return null;

    token = await getToken();
    if (token == null || token.isEmpty) return null;
    return token;
  }
}
