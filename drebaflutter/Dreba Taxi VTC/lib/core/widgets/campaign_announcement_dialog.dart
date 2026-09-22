import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/campaign_engagement_service.dart';
import '../services/notification_service.dart';
import '../theme/app_theme.dart';
import '../utils/haptic_feedback_helper.dart';
import '../utils/notification_inbox_helper.dart';

/// Pop-up campagne / annonce (style grandes apps VTC).
class CampaignAnnouncementDialog extends StatelessWidget {
  const CampaignAnnouncementDialog({
    super.key,
    required this.item,
    required this.role,
  });

  final Map<String, dynamic> item;
  final String role;

  static Future<void> showIfNeeded({
    required BuildContext context,
    required Map<String, dynamic> item,
    required String role,
  }) async {
    final campaignId = (item['campaignId'] as String?)?.trim() ?? '';
    if (campaignId.isNotEmpty &&
        await CampaignEngagementService.wasDismissed(campaignId)) {
      return;
    }
    if (!context.mounted) return;
    await showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Fermer',
      barrierColor: Colors.black.withValues(alpha: 0.55),
      transitionDuration: const Duration(milliseconds: 280),
      pageBuilder: (ctx, _, __) => CampaignAnnouncementDialog(
        item: item,
        role: role,
      ),
      transitionBuilder: (ctx, anim, _, child) {
        final curved = CurvedAnimation(parent: anim, curve: Curves.easeOutCubic);
        return FadeTransition(
          opacity: curved,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.94, end: 1).animate(curved),
            child: child,
          ),
        );
      },
    );
  }

  String get _title =>
      ((item['title'] as String?)?.trim().isNotEmpty ?? false)
          ? (item['title'] as String).trim()
          : 'Dréba VTC';

  String get _body => (item['message'] as String?)?.trim() ??
      (item['body'] as String?)?.trim() ??
      '';

  String get _imageUrl => (item['imageUrl'] as String?)?.trim() ?? '';
  String get _ctaLabel => (item['ctaLabel'] as String?)?.trim() ?? '';
  String get _ctaUrl => (item['ctaUrl'] as String?)?.trim() ?? '';
  String get _screen =>
      (item['ctaScreen'] as String?)?.trim().isNotEmpty == true
          ? (item['ctaScreen'] as String).trim()
          : ((item['screen'] as String?)?.trim() ?? '');
  String get _campaignId => (item['campaignId'] as String?)?.trim() ?? '';
  String get _type => (item['type'] as String?)?.trim() ?? 'announcement';

  Future<void> _open(BuildContext context) async {
    HapticFeedbackHelper.light();
    await CampaignEngagementService.recordOpen(
      campaignId: _campaignId,
      recipientKey: item['_recipientKey']?.toString(),
      clicked: true,
    );
    if (_campaignId.isNotEmpty) {
      await CampaignEngagementService.markDismissed(_campaignId);
    }
    if (context.mounted) Navigator.of(context).pop();
    if (_ctaUrl.isNotEmpty) {
      final uri = Uri.tryParse(_ctaUrl);
      if (uri != null && await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
        return;
      }
    }
    await NotificationService.handleInAppNotificationTap(
      type: _type,
      bookingId: (item['bookingId'] as String?)?.trim(),
      screen: _screen,
      source: 'campaign_modal',
    );
  }

  Future<void> _dismiss(BuildContext context) async {
    if (_campaignId.isNotEmpty) {
      await CampaignEngagementService.markDismissed(_campaignId);
      await CampaignEngagementService.recordOpen(
        campaignId: _campaignId,
        recipientKey: item['_recipientKey']?.toString(),
      );
    }
    if (context.mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = NotificationInboxHelper.accentForType(_type, isDark: isDark);
    final cta = _ctaLabel.isNotEmpty ? _ctaLabel : 'OK';

    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 22),
        child: Material(
          color: Colors.transparent,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Container(
              decoration: BoxDecoration(
                color: isDark ? AppTheme.darkCard : Colors.white,
                borderRadius: BorderRadius.circular(24),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.25),
                    blurRadius: 28,
                    offset: const Offset(0, 12),
                  ),
                ],
              ),
              clipBehavior: Clip.antiAlias,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_imageUrl.isNotEmpty)
                    AspectRatio(
                      aspectRatio: 16 / 9,
                      child: CachedNetworkImage(
                        imageUrl: _imageUrl,
                        fit: BoxFit.cover,
                        errorWidget: (_, __, ___) => const SizedBox.shrink(),
                      ),
                    ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(22, 20, 22, 8),
                    child: Column(
                      children: [
                        Icon(
                          NotificationInboxHelper.iconForType(_type),
                          color: accent,
                          size: 32,
                        ),
                        const SizedBox(height: 10),
                        Text(
                          NotificationInboxHelper.categoryLabel(_type),
                          style: GoogleFonts.poppins(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: accent,
                            letterSpacing: 0.4,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          _title,
                          textAlign: TextAlign.center,
                          style: GoogleFonts.poppins(
                            fontSize: 20,
                            fontWeight: FontWeight.w700,
                            height: 1.2,
                          ),
                        ),
                        if (_body.isNotEmpty) ...[
                          const SizedBox(height: 10),
                          Text(
                            _body,
                            textAlign: TextAlign.center,
                            style: GoogleFonts.poppins(
                              fontSize: 14,
                              height: 1.45,
                              color: isDark
                                  ? AppTheme.darkTextSecondary
                                  : AppTheme.grey700,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 8, 18, 20),
                    child: Column(
                      children: [
                        SizedBox(
                          width: double.infinity,
                          height: 48,
                          child: FilledButton(
                            onPressed: () => _open(context),
                            style: FilledButton.styleFrom(
                              backgroundColor: AppTheme.accentGold,
                              foregroundColor: Colors.black,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                            child: Text(
                              cta,
                              style: GoogleFonts.poppins(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: () => _dismiss(context),
                          child: Text(
                            'Plus tard',
                            style: GoogleFonts.poppins(
                              fontWeight: FontWeight.w500,
                              color: isDark
                                  ? AppTheme.darkTextSecondary
                                  : AppTheme.grey600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
