import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../services/firestore_service.dart';
import '../services/notification_service.dart';
import '../theme/app_theme.dart';
import '../utils/haptic_feedback_helper.dart';
import '../utils/notification_inbox_helper.dart';
import '../utils/responsive_helper.dart';

enum NotificationInboxRole { client, driver }

/// Bottom sheet inbox unifié (client / chauffeur) — UX type Uber/Bolt :
/// liste triée, badge non-lu, icône par nature, « Tout marquer comme lu »,
/// tap → mark read + redirection via [NotificationService.handleInAppNotificationTap].
Future<void> showNotificationInboxSheet({
  required BuildContext context,
  required NotificationInboxRole role,
  required FirestoreService firestore,
  String? clientPhoneE164,
  String? clientId,
  String? driverId,
  String? driverPhoneE164,
}) {
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    builder: (sheetContext) {
      return _NotificationInboxSheet(
        role: role,
        firestore: firestore,
        clientPhoneE164: clientPhoneE164,
        clientId: clientId,
        driverId: driverId,
        driverPhoneE164: driverPhoneE164,
      );
    },
  );
}

class _NotificationInboxSheet extends StatefulWidget {
  const _NotificationInboxSheet({
    required this.role,
    required this.firestore,
    this.clientPhoneE164,
    this.clientId,
    this.driverId,
    this.driverPhoneE164,
  });

  final NotificationInboxRole role;
  final FirestoreService firestore;
  final String? clientPhoneE164;
  final String? clientId;
  final String? driverId;
  final String? driverPhoneE164;

  @override
  State<_NotificationInboxSheet> createState() =>
      _NotificationInboxSheetState();
}

class _NotificationInboxSheetState extends State<_NotificationInboxSheet> {
  bool _markingAll = false;
  bool _purgeStarted = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _purgeExpiredOnce());
  }

  Future<void> _purgeExpiredOnce() async {
    if (_purgeStarted) return;
    _purgeStarted = true;
    try {
      if (widget.role == NotificationInboxRole.client) {
        await widget.firestore.purgeExpiredClientNotificationsForSession(
          clientPhoneE164: widget.clientPhoneE164,
          clientId: widget.clientId,
        );
      } else {
        await widget.firestore.purgeExpiredDriverNotificationsForSession(
          driverId: widget.driverId,
          driverPhoneE164: widget.driverPhoneE164,
        );
      }
    } catch (_) {}
  }

  Stream<List<Map<String, dynamic>>> get _stream {
    if (widget.role == NotificationInboxRole.client) {
      return widget.firestore.watchClientNotificationsForSession(
        clientPhoneE164: widget.clientPhoneE164,
        clientId: widget.clientId,
      );
    }
    return widget.firestore.watchDriverNotificationsForSession(
      driverId: widget.driverId,
      driverPhoneE164: widget.driverPhoneE164,
    );
  }

  Future<void> _markAllRead() async {
    if (_markingAll) return;
    setState(() => _markingAll = true);
    HapticFeedbackHelper.selection();
    try {
      if (widget.role == NotificationInboxRole.client) {
        await widget.firestore.markAllClientNotificationsReadForSession(
          clientPhoneE164: widget.clientPhoneE164,
          clientId: widget.clientId,
        );
      } else {
        await widget.firestore.markAllDriverNotificationsReadForSession(
          driverId: widget.driverId,
          driverPhoneE164: widget.driverPhoneE164,
        );
      }
    } finally {
      if (mounted) setState(() => _markingAll = false);
    }
  }

  Future<void> _onTapItem(Map<String, dynamic> n) async {
    HapticFeedbackHelper.light();
    final id = n['id']?.toString();
    final recipientKey = n['_recipientKey']?.toString();
    final isRead = n['isRead'] == true;
    final type = (n['type'] as String?)?.trim();
    final bookingId = (n['bookingId'] as String?)?.trim();
    final screen = (n['screen'] as String?)?.trim();

    if (mounted) Navigator.pop(context);

    if (!isRead && id != null && id.isNotEmpty) {
      try {
        if (widget.role == NotificationInboxRole.client) {
          if (recipientKey != null && recipientKey.isNotEmpty) {
            await widget.firestore.markClientNotificationReadForSession(
              notificationId: id,
              recipientKey: recipientKey,
            );
          } else if ((widget.clientPhoneE164 ?? '').isNotEmpty) {
            await widget.firestore.markClientNotificationRead(
              widget.clientPhoneE164!,
              id,
            );
          }
        } else {
          if (recipientKey != null && recipientKey.isNotEmpty) {
            await widget.firestore.markDriverNotificationReadForSession(
              notificationId: id,
              recipientKey: recipientKey,
            );
          } else if ((widget.driverId ?? '').isNotEmpty) {
            await widget.firestore.markDriverNotificationRead(
              widget.driverId!,
              id,
            );
          }
        }
      } catch (_) {}
    }

    await NotificationService.handleInAppNotificationTap(
      type: type,
      bookingId: bookingId,
      screen: screen,
      source: 'inbox_sheet',
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final emptyHint = widget.role == NotificationInboxRole.client
        ? 'Vous serez notifié ici de vos courses, paiements et offres.'
        : 'Vous serez notifié ici des demandes, messages et paiements.';

    return Container(
      height: MediaQuery.sizeOf(context).height * 0.68,
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: Column(
        children: [
          Container(
            margin: const EdgeInsets.only(top: 12, bottom: 8),
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: theme.dividerColor,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 12, 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Notifications',
                    style: GoogleFonts.poppins(
                      fontSize: ResponsiveHelper.titleFontSize(context),
                      fontWeight: FontWeight.w700,
                      color: theme.colorScheme.onSurface,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: _markingAll ? null : _markAllRead,
                  child: _markingAll
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Text(
                          'Tout lire',
                          style: GoogleFonts.poppins(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: AppTheme.accentGold,
                          ),
                        ),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: StreamBuilder<List<Map<String, dynamic>>>(
              stream: _stream,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting &&
                    !snapshot.hasData) {
                  return const Center(
                    child: CircularProgressIndicator(
                      color: AppTheme.accentGold,
                    ),
                  );
                }
                final notifications = NotificationInboxHelper.visibleInboxItems(
                  snapshot.data ?? const [],
                );
                if (notifications.isEmpty) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.notifications_none_rounded,
                            size: 64,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                          const SizedBox(height: 16),
                          Text(
                            'Aucune notification',
                            style: GoogleFonts.poppins(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            emptyHint,
                            textAlign: TextAlign.center,
                            style: GoogleFonts.poppins(
                              fontSize: 14,
                              color: isDark
                                  ? AppTheme.darkTextSecondary
                                  : AppTheme.grey500,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }
                return ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                  itemCount: notifications.length,
                  itemBuilder: (context, index) {
                    final n = notifications[index];
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: _InboxTile(
                        notification: n,
                        onTap: () => _onTapItem(n),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _InboxTile extends StatelessWidget {
  const _InboxTile({
    required this.notification,
    required this.onTap,
  });

  final Map<String, dynamic> notification;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final title = (notification['title'] as String?)?.trim().isNotEmpty == true
        ? (notification['title'] as String).trim()
        : 'Notification';
    final message = (notification['message'] as String?)?.trim() ?? '';
    final isRead = notification['isRead'] == true;
    final type = notification['type'] as String?;
    final createdAt = notification['createdAt'] as DateTime?;
    final time = createdAt != null
        ? NotificationInboxHelper.formatRelativeTime(createdAt)
        : '';
    final accent = NotificationInboxHelper.accentForType(type, isDark: isDark);
    final icon = NotificationInboxHelper.iconForType(type);
    final category = NotificationInboxHelper.categoryLabel(type);
    final borderColor = isRead
        ? (isDark ? AppTheme.darkBorder : AppTheme.grey200)
        : accent.withValues(alpha: isDark ? 0.45 : 0.35);

    return Material(
      color: isRead
          ? theme.colorScheme.surface
          : accent.withValues(alpha: isDark ? 0.08 : 0.06),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: borderColor),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.14),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, color: accent, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: accent.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            category,
                            style: GoogleFonts.poppins(
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                              color: accent,
                            ),
                          ),
                        ),
                        const Spacer(),
                        if (time.isNotEmpty)
                          Text(
                            time,
                            style: GoogleFonts.poppins(
                              fontSize: 11,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      title,
                      style: GoogleFonts.poppins(
                        fontSize: 14,
                        fontWeight: isRead ? FontWeight.w600 : FontWeight.w700,
                        color: theme.colorScheme.onSurface,
                      ),
                    ),
                    if (message.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        message,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.poppins(
                          fontSize: 13,
                          height: 1.35,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (!isRead) ...[
                const SizedBox(width: 8),
                Container(
                  width: 8,
                  height: 8,
                  margin: const EdgeInsets.only(top: 4),
                  decoration: BoxDecoration(
                    color: accent,
                    shape: BoxShape.circle,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
