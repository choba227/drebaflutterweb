import 'dart:async';

import 'package:flutter/foundation.dart';

import '../services/sound_service.dart';
import '../utils/notification_inbox_helper.dart';

/// Écoute le flux de notifications (client ou chauffeur) :
/// - met à jour le compteur non lus (badge cloche)
/// - joue un son + toast pour chaque *nouvelle* notification
///
/// Une courte période de grâce après [start] absorbe le backlog et les
/// fusions multi-clés Firestore, pour éviter des toasts sur l’historique.
class NotificationBellListener {
  NotificationBellListener({
    required Stream<List<Map<String, dynamic>>> stream,
    required void Function(int unreadCount) onUnreadCountChanged,
    required void Function({
      required String title,
      required String body,
      String? type,
      String? bookingId,
      String? screen,
      Map<String, dynamic>? item,
    }) onNewNotification,
    bool Function()? soundsEnabled,
    Duration primeGrace = const Duration(milliseconds: 1800),
  })  : _stream = stream,
        _onUnreadCountChanged = onUnreadCountChanged,
        _onNewNotification = onNewNotification,
        _soundsEnabled = soundsEnabled,
        _primeGrace = primeGrace;

  final Stream<List<Map<String, dynamic>>> _stream;
  final void Function(int unreadCount) _onUnreadCountChanged;
  final void Function({
    required String title,
    required String body,
    String? type,
    String? bookingId,
    String? screen,
    Map<String, dynamic>? item,
  }) _onNewNotification;
  final bool Function()? _soundsEnabled;
  final Duration _primeGrace;

  StreamSubscription<List<Map<String, dynamic>>>? _subscription;
  Timer? _primeTimer;
  final Set<String> _knownIds = <String>{};
  bool _readyToAlert = false;
  Map<String, dynamic>? _pendingModal;

  void start() {
    _subscription?.cancel();
    _primeTimer?.cancel();
    _readyToAlert = false;
    _knownIds.clear();
    _subscription = _stream.listen(
      _onData,
      onError: (Object e) {
        debugPrint('NotificationBellListener error: $e');
      },
    );
    _primeTimer = Timer(_primeGrace, () {
      _readyToAlert = true;
      final pending = _pendingModal;
      _pendingModal = null;
      if (pending != null) _emit(pending);
    });
  }

  void _onData(List<Map<String, dynamic>> items) {
    final visible = NotificationInboxHelper.visibleInboxItems(items);
    final unread = visible.where((n) => n['isRead'] != true).length;
    _onUnreadCountChanged(unread);

    final ids = <String>{};
    for (final n in visible) {
      final id = _stableId(n);
      if (id != null) ids.add(id);
    }

    if (!_readyToAlert) {
      _knownIds
        ..clear()
        ..addAll(ids);
      final unreadModals = visible.where((n) {
        return n['isRead'] != true && NotificationInboxHelper.wantsModal(n);
      }).toList();
      _pendingModal = unreadModals.isEmpty ? null : unreadModals.first;
      return;
    }

    final newcomers = <Map<String, dynamic>>[];
    for (final n in visible) {
      final id = _stableId(n);
      if (id == null) continue;
      if (!_knownIds.contains(id)) newcomers.add(n);
    }

    _knownIds
      ..clear()
      ..addAll(ids);

    if (newcomers.isEmpty) return;

    newcomers.sort((a, b) {
      final aDt = a['createdAt'] as DateTime?;
      final bDt = b['createdAt'] as DateTime?;
      if (aDt == null && bDt == null) return 0;
      if (aDt == null) return 1;
      if (bDt == null) return -1;
      return bDt.compareTo(aDt);
    });

    final latest = newcomers.first;
    _emit(latest);
  }

  void _emit(Map<String, dynamic> latest) {
    final title = ((latest['title'] as String?)?.trim().isNotEmpty ?? false)
        ? (latest['title'] as String).trim()
        : 'Nouvelle notification';
    final body = (latest['message'] as String?)?.trim() ?? '';
    final type = (latest['type'] as String?)?.trim();
    final bookingId = (latest['bookingId'] as String?)?.trim();
    final screen = (latest['screen'] as String?)?.trim();

    final playSound = _soundsEnabled?.call() ?? true;
    if (playSound) {
      unawaited(SoundService().playNotificationBackground());
    }
    _onNewNotification(
      title: title,
      body: body,
      type: type,
      bookingId: bookingId,
      screen: screen,
      item: latest,
    );
  }

  String? _stableId(Map<String, dynamic> n) {
    final uid = n['notificationUid']?.toString();
    if (uid != null && uid.isNotEmpty) return uid;
    final id = n['id']?.toString();
    if (id == null || id.isEmpty) return null;
    final key = n['_recipientKey']?.toString();
    return key != null && key.isNotEmpty ? '$key:$id' : id;
  }

  void dispose() {
    _primeTimer?.cancel();
    _primeTimer = null;
    _subscription?.cancel();
    _subscription = null;
  }
}
