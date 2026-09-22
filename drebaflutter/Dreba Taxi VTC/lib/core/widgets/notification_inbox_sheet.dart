import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/campaign_engagement_service.dart';
import '../services/firestore_service.dart';
import '../services/notification_service.dart';
import '../theme/app_theme.dart';
import '../utils/haptic_feedback_helper.dart';
import '../utils/notification_inbox_helper.dart';

enum NotificationInboxRole { client, driver }

/// Bottom sheet inbox unifié (client / chauffeur) — design type Uber/Bolt :
/// liste propre, icône par nature, non-lus mis en avant, « Tout marquer comme lu »,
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
    barrierColor: Colors.black.withValues(alpha: 0.45),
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

  /// Horodatage du « Tout lire » : les notifs antérieures s’affichent lues
  /// immédiatement, sans toucher aux nouvelles arrivées ensuite.
  DateTime? _optimisticReadBefore;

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

  List<Map<String, dynamic>> _displayItems(List<Map<String, dynamic>> raw) {
    final items = NotificationInboxHelper.visibleInboxItems(raw);
    final cutoff = _optimisticReadBefore;
    if (cutoff == null) return items;
    return items
        .map((n) {
          final createdAt = n['createdAt'] as DateTime?;
          final wasPresentAtMarkAll =
              createdAt == null || !createdAt.isAfter(cutoff);
          if (!wasPresentAtMarkAll || n['isRead'] == true) return n;
          return <String, dynamic>{...n, 'isRead': true};
        })
        .toList(growable: false);
  }

  Future<void> _markAllRead() async {
    if (_markingAll) return;
    setState(() {
      _markingAll = true;
      _optimisticReadBefore = DateTime.now();
    });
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
    } catch (_) {
      if (mounted) setState(() => _optimisticReadBefore = null);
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
    final screen = (n['ctaScreen'] as String?)?.trim().isNotEmpty == true
        ? (n['ctaScreen'] as String).trim()
        : (n['screen'] as String?)?.trim();
    final campaignId = (n['campaignId'] as String?)?.trim() ?? '';
    final ctaUrl = (n['ctaUrl'] as String?)?.trim() ?? '';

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

    if (campaignId.isNotEmpty) {
      await CampaignEngagementService.recordOpen(
        campaignId: campaignId,
        recipientKey: recipientKey,
        clicked: true,
      );
    }

    if (ctaUrl.isNotEmpty) {
      final uri = Uri.tryParse(ctaUrl);
      if (uri != null && await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
        return;
      }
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
    final sheetBg = isDark ? AppTheme.darkSurfaceContainer : Colors.white;
    final emptyHint = widget.role == NotificationInboxRole.client
        ? 'Courses, paiements et offres apparaîtront ici.'
        : 'Demandes, messages et paiements apparaîtront ici.';
    final bottomSafe = MediaQuery.paddingOf(context).bottom;

    return Container(
      height: MediaQuery.sizeOf(context).height * 0.72,
      decoration: BoxDecoration(
        color: sheetBg,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.35 : 0.12),
            blurRadius: 28,
            offset: const Offset(0, -6),
          ),
        ],
      ),
      child: Column(
        children: [
          const SizedBox(height: 10),
          Container(
            width: 44,
            height: 5,
            decoration: BoxDecoration(
              color: isDark ? AppTheme.darkBorder : AppTheme.grey300,
              borderRadius: BorderRadius.circular(999),
            ),
          ),
          Expanded(
            child: StreamBuilder<List<Map<String, dynamic>>>(
              stream: _stream,
              builder: (context, snapshot) {
                final notifications = _displayItems(snapshot.data ?? const []);
                final unread = notifications
                    .where((n) => n['isRead'] != true)
                    .length;
                final loading = snapshot.connectionState ==
                        ConnectionState.waiting &&
                    !snapshot.hasData;

                return Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(22, 18, 16, 12),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Notifications',
                                  style: GoogleFonts.poppins(
                                    fontSize: 22,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: -0.4,
                                    height: 1.15,
                                    color: theme.colorScheme.onSurface,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  loading
                                      ? 'Chargement…'
                                      : unread > 0
                                          ? '$unread non lue${unread > 1 ? 's' : ''}'
                                          : notifications.isEmpty
                                              ? 'Boîte vide'
                                              : 'Tout est à jour',
                                  style: GoogleFonts.poppins(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w500,
                                    color: unread > 0
                                        ? AppTheme.accentGold
                                        : (isDark
                                            ? AppTheme.darkTextSecondary
                                            : AppTheme.grey600),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (!loading && unread > 0)
                            TextButton(
                              onPressed: _markingAll ? null : _markAllRead,
                              style: TextButton.styleFrom(
                                foregroundColor: AppTheme.accentGold,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 8,
                                ),
                                visualDensity: VisualDensity.compact,
                              ),
                              child: _markingAll
                                  ? const SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: AppTheme.accentGold,
                                      ),
                                    )
                                  : Text(
                                      'Tout lire',
                                      style: GoogleFonts.poppins(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                            ),
                        ],
                      ),
                    ),
                    Divider(
                      height: 1,
                      thickness: 1,
                      color: isDark ? AppTheme.darkBorder : AppTheme.grey100,
                    ),
                    Expanded(
                      child: loading
                          ? const Center(
                              child: CircularProgressIndicator(
                                color: AppTheme.accentGold,
                              ),
                            )
                          : notifications.isEmpty
                              ? _EmptyInbox(
                                  isDark: isDark,
                                  hint: emptyHint,
                                )
                              : ListView.separated(
                                  padding: EdgeInsets.fromLTRB(
                                    0,
                                    4,
                                    0,
                                    20 + bottomSafe,
                                  ),
                                  itemCount: notifications.length,
                                  separatorBuilder: (_, __) => Divider(
                                    height: 1,
                                    indent: 76,
                                    endIndent: 20,
                                    color: isDark
                                        ? AppTheme.darkBorder
                                        : AppTheme.grey100,
                                  ),
                                  itemBuilder: (context, index) {
                                    final n = notifications[index];
                                    return _InboxTile(
                                      notification: n,
                                      onTap: () => _onTapItem(n),
                                    );
                                  },
                                ),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyInbox extends StatelessWidget {
  const _EmptyInbox({required this.isDark, required this.hint});

  final bool isDark;
  final String hint;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 36),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 88,
              height: 88,
              decoration: BoxDecoration(
                color: isDark
                    ? AppTheme.accentGold.withValues(alpha: 0.1)
                    : AppTheme.accentGold.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.notifications_none_rounded,
                size: 40,
                color: isDark
                    ? AppTheme.darkAccentYellow
                    : AppTheme.accentGold.withValues(alpha: 0.9),
              ),
            ),
            const SizedBox(height: 20),
            Text(
              'Aucune notification',
              style: GoogleFonts.poppins(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: Theme.of(context).colorScheme.onSurface,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              hint,
              textAlign: TextAlign.center,
              style: GoogleFonts.poppins(
                fontSize: 14,
                height: 1.4,
                color: isDark ? AppTheme.darkTextSecondary : AppTheme.grey600,
              ),
            ),
          ],
        ),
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

    return Material(
      color: isRead
          ? Colors.transparent
          : (isDark
              ? AppTheme.accentGold.withValues(alpha: 0.06)
              : const Color(0xFFFFF8E7)),
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 14, 16, 14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: isDark ? 0.16 : 0.12),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(icon, color: accent, size: 22),
                  ),
                  if (!isRead)
                    Positioned(
                      right: -1,
                      top: -1,
                      child: Container(
                        width: 11,
                        height: 11,
                        decoration: BoxDecoration(
                          color: accent,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: isDark
                                ? AppTheme.darkSurfaceContainer
                                : Colors.white,
                            width: 2,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Text(
                            title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.poppins(
                              fontSize: 15,
                              fontWeight:
                                  isRead ? FontWeight.w600 : FontWeight.w700,
                              height: 1.25,
                              letterSpacing: -0.1,
                              color: theme.colorScheme.onSurface,
                            ),
                          ),
                        ),
                        if (time.isNotEmpty) ...[
                          const SizedBox(width: 10),
                          Text(
                            time,
                            style: GoogleFonts.poppins(
                              fontSize: 11,
                              fontWeight: FontWeight.w500,
                              color: isDark
                                  ? AppTheme.darkTextTertiary
                                  : AppTheme.grey500,
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      category.toUpperCase(),
                      style: GoogleFonts.poppins(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.6,
                        color: accent.withValues(alpha: 0.95),
                      ),
                    ),
                    if (message.isNotEmpty) ...[
                      const SizedBox(height: 5),
                      Text(
                        message,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.poppins(
                          fontSize: 13,
                          height: 1.35,
                          fontWeight: FontWeight.w400,
                          color: isDark
                              ? AppTheme.darkTextSecondary
                              : AppTheme.grey600,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Padding(
                padding: const EdgeInsets.only(top: 14),
                child: Icon(
                  Icons.chevron_right_rounded,
                  size: 20,
                  color: isDark ? AppTheme.darkTextTertiary : AppTheme.grey400,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
