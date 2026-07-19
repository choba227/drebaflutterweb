import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../theme/app_theme.dart';

/// Toast in-app léger pour les pages course (messages, changements de phase).
/// Auto-dismiss, swipable, style soft — pas de bandeau permanent.
class RideInAppToast {
  RideInAppToast._();

  static void show(
    BuildContext context, {
    required String message,
    IconData icon = Icons.notifications_none_rounded,
    Color? accent,
    VoidCallback? onAction,
    String? actionLabel,
    Duration duration = const Duration(milliseconds: 2600),
  }) {
    if (!context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger.clearSnackBars();

    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final accentColor = accent ?? AppTheme.primaryOrange;
    final surface = isDark ? AppTheme.darkCard : Colors.white;
    final textColor = isDark ? Colors.white : const Color(0xFF1F2937);
    final border = accentColor.withValues(alpha: isDark ? 0.35 : 0.22);

    messenger.showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        duration: duration,
        dismissDirection: DismissDirection.horizontal,
        elevation: 0,
        backgroundColor: Colors.transparent,
        padding: EdgeInsets.zero,
        margin: const EdgeInsets.fromLTRB(14, 0, 14, 20),
        content: Material(
          color: Colors.transparent,
          child: Container(
            padding: const EdgeInsets.fromLTRB(12, 11, 8, 11),
            decoration: BoxDecoration(
              color: surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: border),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: isDark ? 0.28 : 0.08),
                  blurRadius: 16,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: accentColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(icon, size: 18, color: accentColor),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    message,
                    style: GoogleFonts.poppins(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: textColor,
                      height: 1.3,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (onAction != null &&
                    actionLabel != null &&
                    actionLabel.isNotEmpty) ...[
                  const SizedBox(width: 4),
                  TextButton(
                    onPressed: () {
                      messenger.hideCurrentSnackBar();
                      onAction();
                    },
                    style: TextButton.styleFrom(
                      foregroundColor: accentColor,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      minimumSize: const Size(0, 32),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: Text(
                      actionLabel,
                      style: GoogleFonts.poppins(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
                IconButton(
                  onPressed: messenger.hideCurrentSnackBar,
                  icon: Icon(
                    Icons.close_rounded,
                    size: 18,
                    color: textColor.withValues(alpha: 0.45),
                  ),
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 32,
                    minHeight: 32,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static void showChatMessage(
    BuildContext context, {
    required String message,
    required VoidCallback onOpen,
  }) {
    show(
      context,
      message: message,
      icon: Icons.chat_bubble_outline_rounded,
      accent: AppTheme.primaryOrange,
      actionLabel: 'Ouvrir',
      onAction: onOpen,
      duration: const Duration(milliseconds: 2800),
    );
  }

  static void showStatus(
    BuildContext context, {
    required String message,
    IconData icon = Icons.info_outline_rounded,
    Color? accent,
  }) {
    show(
      context,
      message: message,
      icon: icon,
      accent: accent ?? AppTheme.primaryOrange,
      duration: const Duration(milliseconds: 2400),
    );
  }

  /// Toast cloche : titre (+ extrait optionnel), auto-dismiss.
  static void showNotification(
    BuildContext context, {
    required String title,
    String? body,
    VoidCallback? onOpen,
  }) {
    final excerpt = (body ?? '').trim();
    final message = excerpt.isEmpty
        ? title
        : (excerpt.length > 72 ? '$title — ${excerpt.substring(0, 69)}…' : '$title — $excerpt');
    show(
      context,
      message: message,
      icon: Icons.notifications_active_outlined,
      accent: AppTheme.accentGold,
      actionLabel: onOpen != null ? 'Voir' : null,
      onAction: onOpen,
      duration: const Duration(milliseconds: 3200),
    );
  }
}
