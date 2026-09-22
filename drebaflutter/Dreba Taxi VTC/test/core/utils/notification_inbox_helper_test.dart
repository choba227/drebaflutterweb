import 'package:flutter_test/flutter_test.dart';
import 'package:dreba_taxi_vtc/core/utils/notification_inbox_helper.dart';

void main() {
  group('NotificationInboxHelper', () {
    test('TTL new_booking is short', () {
      expect(
        NotificationInboxHelper.ttlForType('new_booking'),
        const Duration(hours: 6),
      );
    });

    test('expired by createdAt + TTL', () {
      final n = <String, dynamic>{
        'type': 'new_booking',
        'createdAt': DateTime.now().subtract(const Duration(hours: 7)),
      };
      expect(NotificationInboxHelper.isExpired(n), isTrue);
    });

    test('not expired within TTL', () {
      final n = <String, dynamic>{
        'type': 'promo',
        'createdAt': DateTime.now().subtract(const Duration(days: 1)),
      };
      expect(NotificationInboxHelper.isExpired(n), isFalse);
    });

    test('visibleInboxItems filters expired', () {
      final now = DateTime(2026, 7, 19, 12);
      final items = [
        {
          'id': '1',
          'type': 'new_booking',
          'createdAt': now.subtract(const Duration(hours: 1)),
          'urgency': 'critical',
        },
        {
          'id': '2',
          'type': 'new_booking',
          'createdAt': now.subtract(const Duration(hours: 8)),
          'urgency': 'critical',
        },
      ];
      final visible = NotificationInboxHelper.visibleInboxItems(
        items,
        now: now,
      );
      expect(visible.length, 1);
      expect(visible.first['id'], '1');
    });

    test('category and icon for ride_chat', () {
      expect(NotificationInboxHelper.categoryLabel('ride_chat'), 'Message');
      expect(
        NotificationInboxHelper.iconForType('ride_chat'),
        isNotNull,
      );
    });

    test('dedupes new_booking by bookingId keeping newest', () {
      final now = DateTime(2026, 7, 19, 12);
      final items = [
        {
          'id': 'a2',
          'type': 'new_booking',
          'bookingId': 'b1',
          'createdAt': now,
          'urgency': 'critical',
        },
        {
          'id': 'a1',
          'type': 'new_booking',
          'bookingId': 'b1',
          'createdAt': now.subtract(const Duration(minutes: 2)),
          'urgency': 'critical',
        },
      ];
      final visible = NotificationInboxHelper.visibleInboxItems(
        items,
        now: now,
      );
      expect(visible.length, 1);
      expect(visible.first['id'], 'a2');
    });

    test('sorts newest to oldest ignoring urgency', () {
      final now = DateTime(2026, 7, 19, 12);
      final items = [
        {
          'id': 'old-critical',
          'type': 'promo',
          'createdAt': now.subtract(const Duration(hours: 5)),
          'urgency': 'critical',
        },
        {
          'id': 'newest-normal',
          'type': 'promo',
          'createdAt': now.subtract(const Duration(minutes: 10)),
          'urgency': 'normal',
        },
        {
          'id': 'mid-high',
          'type': 'wallet_update',
          'createdAt': now.subtract(const Duration(hours: 1)),
          'urgency': 'high',
        },
      ];
      final visible = NotificationInboxHelper.visibleInboxItems(
        items,
        now: now,
      );
      expect(visible.map((n) => n['id']).toList(), [
        'newest-normal',
        'mid-high',
        'old-critical',
      ]);
    });
    test('campaign types have inbox labels', () {
      expect(NotificationInboxHelper.categoryLabel('announcement'), 'Annonce');
      expect(NotificationInboxHelper.categoryLabel('alert'), 'Alerte');
      expect(NotificationInboxHelper.categoryLabel('admin_message'), 'Message Dréba');
      expect(NotificationInboxHelper.isCampaignType('promo'), isTrue);
      expect(
        NotificationInboxHelper.wantsModal({'presentation': 'modal'}),
        isTrue,
      );
      expect(
        NotificationInboxHelper.wantsModal({
          'type': 'promo',
          'presentation': 'toast',
        }),
        isFalse,
      );
      expect(
        NotificationInboxHelper.ttlForType('announcement'),
        const Duration(days: 14),
      );
    });

    test('dedupes support_chat by threadId keeping newest', () {
      final now = DateTime(2026, 9, 22, 12);
      final items = [
        {
          'id': 's2',
          'type': 'support_chat',
          'threadId': 'u1',
          'createdAt': now,
        },
        {
          'id': 's1',
          'type': 'support_chat',
          'threadId': 'u1',
          'createdAt': now.subtract(const Duration(minutes: 3)),
        },
      ];
      final visible = NotificationInboxHelper.visibleInboxItems(
        items,
        now: now,
      );
      expect(visible.length, 1);
      expect(visible.first['id'], 's2');
    });

    test('support_chat is a chat, not a modal campaign', () {
      expect(NotificationInboxHelper.categoryLabel('support_chat'), 'Support');
      expect(
        NotificationInboxHelper.ttlForType('support_chat'),
        const Duration(days: 7),
      );
      expect(NotificationInboxHelper.isCampaignType('support_chat'), isFalse);
      expect(
        NotificationInboxHelper.wantsModal({'type': 'support_chat'}),
        isFalse,
      );
    });
  });
}
