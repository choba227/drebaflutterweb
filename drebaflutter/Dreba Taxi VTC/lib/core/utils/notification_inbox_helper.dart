import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Politique inbox type Uber/Bolt : TTL par nature, icônes, libellés.
/// Ne remplace pas le routage push ([NotificationService]) — le complète.
class NotificationInboxHelper {
  NotificationInboxHelper._();

  /// TTL d’existence en inbox (auto-purge après expiration).
  static Duration ttlForType(String? type) {
    switch ((type ?? '').trim().toLowerCase()) {
      case 'new_booking':
        // Offre de course : périme vite.
        return const Duration(hours: 6);
      case 'driver_arrived':
      case 'driver_en_route':
      case 'ride_started':
      case 'arrived_destination':
      case 'booking_update':
        return const Duration(hours: 48);
      case 'ride_chat':
      case 'support_chat':
        return const Duration(days: 7);
      case 'promo':
      case 'favorite_driver_online':
      case 'announcement':
      case 'info':
      case 'alert':
      case 'admin_message':
        return const Duration(days: 14);
      case 'recharge_approved':
      case 'recharge_rejected':
      case 'recharge_status':
      case 'withdrawal_approved':
      case 'withdrawal_rejected':
      case 'withdrawal_update':
      case 'wallet_update':
      case 'payment_confirmed':
      case 'payment_dispute':
      case 'dispute_resolved':
      case 'ride_dispute':
        return const Duration(days: 30);
      case 'account_blocked':
      case 'cancellation_warning':
      case 'lost_item':
        return const Duration(days: 30);
      default:
        return const Duration(days: 14);
    }
  }

  static DateTime? expiresAtFor({
    required String type,
    DateTime? createdAt,
    DateTime? explicitExpiresAt,
  }) {
    if (explicitExpiresAt != null) return explicitExpiresAt;
    final created = createdAt ?? DateTime.now();
    return created.add(ttlForType(type));
  }

  static bool isExpired(Map<String, dynamic> n, {DateTime? now}) {
    final clock = now ?? DateTime.now();
    final type = n['type'] as String? ?? '';
    final createdAt = n['createdAt'] as DateTime?;
    final rawExpires = n['expiresAt'];
    DateTime? expiresAt;
    if (rawExpires is DateTime) {
      expiresAt = rawExpires;
    }
    final resolved = expiresAtFor(
      type: type,
      createdAt: createdAt,
      explicitExpiresAt: expiresAt,
    );
    if (resolved == null) return false;
    return !resolved.isAfter(clock);
  }

  /// Filtre + tri chronologique (plus récent → plus ancien) pour l’affichage inbox.
  static List<Map<String, dynamic>> visibleInboxItems(
    List<Map<String, dynamic>> items, {
    DateTime? now,
  }) {
    final clock = now ?? DateTime.now();
    final filtered = items.where((n) => !isExpired(n, now: clock)).toList();
    filtered.sort(_compareCreatedAtDesc);
    // Une seule entrée « nouvelle demande » par course (relances matching).
    final seenBookingOffers = <String>{};
    final seenSupportThreads = <String>{};
    final deduped = <Map<String, dynamic>>[];
    for (final n in filtered) {
      final type = (n['type'] as String?)?.trim().toLowerCase() ?? '';
      final bookingId = (n['bookingId'] as String?)?.trim() ?? '';
      if (type == 'new_booking' && bookingId.isNotEmpty) {
        if (!seenBookingOffers.add(bookingId)) continue;
      }
      if (type == 'support_chat') {
        final threadId = (n['threadId'] as String?)?.trim() ?? 'support';
        if (!seenSupportThreads.add(threadId)) continue;
      }
      deduped.add(n);
    }
    return deduped;
  }

  /// Plus récent en premier ; les dates manquantes passent en bas.
  static int _compareCreatedAtDesc(Map<String, dynamic> a, Map<String, dynamic> b) {
    final aDt = a['createdAt'] as DateTime?;
    final bDt = b['createdAt'] as DateTime?;
    if (aDt == null && bDt == null) return 0;
    if (aDt == null) return 1;
    if (bDt == null) return -1;
    return bDt.compareTo(aDt);
  }

  static int urgencyRank(String? urgency) {
    switch ((urgency ?? '').trim().toLowerCase()) {
      case 'critical':
        return 3;
      case 'high':
        return 2;
      case 'normal':
        return 1;
      default:
        return 0;
    }
  }

  static IconData iconForType(String? type) {
    switch ((type ?? '').trim().toLowerCase()) {
      case 'new_booking':
        return Icons.local_taxi_rounded;
      case 'driver_arrived':
      case 'driver_en_route':
      case 'ride_started':
      case 'arrived_destination':
      case 'booking_update':
        return Icons.directions_car_filled_rounded;
      case 'ride_chat':
        return Icons.chat_bubble_rounded;
      case 'support_chat':
        return Icons.support_agent_rounded;
      case 'lost_item':
        return Icons.inventory_2_rounded;
      case 'recharge_approved':
      case 'recharge_rejected':
      case 'recharge_status':
      case 'wallet_update':
        return Icons.account_balance_wallet_rounded;
      case 'withdrawal_approved':
      case 'withdrawal_rejected':
      case 'withdrawal_update':
        return Icons.payments_rounded;
      case 'payment_confirmed':
      case 'payment_dispute':
      case 'dispute_resolved':
      case 'ride_dispute':
        return Icons.receipt_long_rounded;
      case 'promo':
      case 'favorite_driver_online':
        return Icons.local_offer_rounded;
      case 'announcement':
      case 'admin_message':
        return Icons.campaign_rounded;
      case 'info':
        return Icons.info_rounded;
      case 'alert':
        return Icons.notification_important_rounded;
      case 'account_blocked':
      case 'cancellation_warning':
        return Icons.warning_amber_rounded;
      default:
        return Icons.notifications_rounded;
    }
  }

  static Color accentForType(String? type, {required bool isDark}) {
    switch ((type ?? '').trim().toLowerCase()) {
      case 'account_blocked':
      case 'cancellation_warning':
      case 'payment_dispute':
      case 'ride_dispute':
        return AppTheme.errorRed;
      case 'recharge_approved':
      case 'withdrawal_approved':
      case 'payment_confirmed':
      case 'dispute_resolved':
        return AppTheme.primaryGreen;
      case 'promo':
      case 'favorite_driver_online':
        return AppTheme.accentGold;
      case 'alert':
        return AppTheme.errorRed;
      case 'announcement':
      case 'admin_message':
      case 'info':
      case 'support_chat':
        return AppTheme.primaryOrange;
      case 'new_booking':
      case 'driver_arrived':
        return AppTheme.primaryOrange;
      default:
        return isDark ? AppTheme.darkAccentYellow : AppTheme.accentGold;
    }
  }

  static String categoryLabel(String? type) {
    switch ((type ?? '').trim().toLowerCase()) {
      case 'new_booking':
        return 'Demande';
      case 'driver_arrived':
      case 'driver_en_route':
      case 'ride_started':
      case 'arrived_destination':
      case 'booking_update':
        return 'Course';
      case 'ride_chat':
        return 'Message';
      case 'support_chat':
        return 'Support';
      case 'lost_item':
        return 'Objet perdu';
      case 'recharge_approved':
      case 'recharge_rejected':
      case 'recharge_status':
      case 'wallet_update':
      case 'withdrawal_approved':
      case 'withdrawal_rejected':
      case 'withdrawal_update':
        return 'Portefeuille';
      case 'payment_confirmed':
      case 'payment_dispute':
      case 'dispute_resolved':
      case 'ride_dispute':
        return 'Paiement';
      case 'promo':
      case 'favorite_driver_online':
        return 'Offre';
      case 'announcement':
        return 'Annonce';
      case 'info':
        return 'Info';
      case 'alert':
        return 'Alerte';
      case 'admin_message':
        return 'Message Dréba';
      case 'account_blocked':
      case 'cancellation_warning':
        return 'Compte';
      default:
        return 'Info';
    }
  }

  static String formatRelativeTime(DateTime dt, {DateTime? now}) {
    final clock = now ?? DateTime.now();
    final diff = clock.difference(dt);
    if (diff.inMinutes < 1) return 'À l\'instant';
    if (diff.inMinutes < 60) return 'Il y a ${diff.inMinutes} min';
    if (diff.inHours < 24) return 'Il y a ${diff.inHours} h';
    if (diff.inDays < 7) return 'Il y a ${diff.inDays} j';
    final d = dt.day.toString().padLeft(2, '0');
    final m = dt.month.toString().padLeft(2, '0');
    return '$d/$m';
  }

  static bool isCampaignType(String? type) {
    switch ((type ?? '').trim().toLowerCase()) {
      case 'promo':
      case 'announcement':
      case 'info':
      case 'alert':
      case 'admin_message':
        return true;
      default:
        return false;
    }
  }

  static bool wantsModal(Map<String, dynamic> n) {
    final presentation = (n['presentation'] as String?)?.trim().toLowerCase();
    if (presentation == 'modal') return true;
    if (presentation == 'toast' || presentation == 'banner') return false;
    return (n['type'] as String?)?.trim().toLowerCase() == 'alert';
  }
}
