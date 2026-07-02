import 'dart:async';

import 'package:flutter/foundation.dart';

import '../services/firestore_service.dart';
import '../services/sound_service.dart';

/// Écoute les messages course et joue un son si l'autre partie écrit
/// pendant que le chat n'est pas ouvert.
class RideChatInAppListener {
  RideChatInAppListener({
    required FirestoreService firestore,
    required String bookingId,
    required String ownRole,
    required bool Function() isChatOpen,
    void Function(int unreadDelta)? onUnreadChanged,
  })  : _firestore = firestore,
        _bookingId = bookingId,
        _ownRole = ownRole,
        _isChatOpen = isChatOpen,
        _onUnreadChanged = onUnreadChanged;

  final FirestoreService _firestore;
  final String _bookingId;
  final String _ownRole;
  final bool Function() _isChatOpen;
  final void Function(int unreadDelta)? _onUnreadChanged;

  StreamSubscription<List<Map<String, dynamic>>>? _subscription;
  int _knownCount = 0;
  bool _primed = false;

  void start() {
    _subscription?.cancel();
    _subscription =
        _firestore.watchRideChatMessages(_bookingId).listen((messages) {
      if (!_primed) {
        _primed = true;
        _knownCount = messages.length;
        return;
      }
      if (messages.length <= _knownCount) {
        _knownCount = messages.length;
        return;
      }

      var incoming = 0;
      for (var i = _knownCount; i < messages.length; i++) {
        final role = (messages[i]['senderRole'] as String?)?.trim() ?? '';
        if (role.isNotEmpty && role != _ownRole) incoming++;
      }
      _knownCount = messages.length;

      if (incoming > 0 && !_isChatOpen()) {
        unawaited(SoundService().playNotificationBackground());
        _onUnreadChanged?.call(incoming);
      }
    }, onError: (e) {
      debugPrint('RideChatInAppListener error: $e');
    });
  }

  void dispose() {
    _subscription?.cancel();
    _subscription = null;
  }
}
