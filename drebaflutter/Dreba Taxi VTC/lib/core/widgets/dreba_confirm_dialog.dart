import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../theme/app_theme.dart';
import '../utils/haptic_feedback_helper.dart';

/// Variante visuelle alignée sur la page parente.
enum DrebaConfirmStyle {
  /// Publication / matching — crème, boutons radius 14.
  search,

  /// Attente chauffeur — panneau blanc, radius 24, CTA orange/noir.
  waiting,
}

/// Dialogue de confirmation stylé (remplace les AlertDialog bruts).
Future<bool?> showDrebaConfirmDialog({
  required BuildContext context,
  required String title,
  required String message,
  required String confirmLabel,
  required String cancelLabel,
  DrebaConfirmStyle style = DrebaConfirmStyle.search,
  bool isDestructive = false,
  IconData? icon,
}) {
  return showDialog<bool>(
    context: context,
    barrierDismissible: false,
    barrierColor: Colors.black.withValues(alpha: 0.45),
    builder: (ctx) => _DrebaConfirmDialog(
      title: title,
      message: message,
      confirmLabel: confirmLabel,
      cancelLabel: cancelLabel,
      style: style,
      isDestructive: isDestructive,
      icon: icon,
    ),
  );
}

class _DrebaConfirmDialog extends StatelessWidget {
  const _DrebaConfirmDialog({
    required this.title,
    required this.message,
    required this.confirmLabel,
    required this.cancelLabel,
    required this.style,
    required this.isDestructive,
    this.icon,
  });

  final String title;
  final String message;
  final String confirmLabel;
  final String cancelLabel;
  final DrebaConfirmStyle style;
  final bool isDestructive;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isSearch = style == DrebaConfirmStyle.search;

    final surface = isDark
        ? AppTheme.darkCard
        : (isSearch ? const Color(0xFFFFFCF7) : Colors.white);
    final border = isDark
        ? AppTheme.darkBorder
        : (isSearch ? const Color(0xFFE8E2D6) : AppTheme.grey200);
    final titleColor = isDark ? Colors.white : const Color(0xFF111827);
    final bodyColor = isDark
        ? AppTheme.darkTextSecondary
        : (isSearch ? const Color(0xFF64748B) : AppTheme.grey600);
    final secondaryBtnBg = isDark
        ? AppTheme.darkSurfaceContainer
        : (isSearch ? const Color(0xFFF1EEE7) : AppTheme.grey100);
    final radius = isSearch ? 18.0 : 24.0;
    final btnRadius = isSearch ? 14.0 : 12.0;

    final confirmBg = isDestructive
        ? AppTheme.errorRed
        : AppTheme.primaryOrange;
    final confirmFg = isDestructive ? Colors.white : AppTheme.primaryBlack;

    final leadingIcon = icon ??
        (isDestructive
            ? Icons.warning_amber_rounded
            : Icons.help_outline_rounded);
    final iconColor = isDestructive
        ? AppTheme.errorRed
        : AppTheme.primaryOrange;

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 400),
        child: Material(
          color: surface,
          borderRadius: BorderRadius.circular(radius),
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(radius),
              border: Border.all(color: border),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: isDark ? 0.35 : 0.12),
                  blurRadius: 28,
                  offset: const Offset(0, 12),
                ),
              ],
            ),
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: border,
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: iconColor.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Icon(leadingIcon, color: iconColor, size: 24),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            style: GoogleFonts.poppins(
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                              color: titleColor,
                              height: 1.25,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            message,
                            style: GoogleFonts.poppins(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w500,
                              color: bodyColor,
                              height: 1.45,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 22),
                Row(
                  children: [
                    Expanded(
                      child: SizedBox(
                        height: 48,
                        child: ElevatedButton(
                          onPressed: () {
                            HapticFeedbackHelper.light();
                            Navigator.of(context).pop(false);
                          },
                          style: ElevatedButton.styleFrom(
                            elevation: 0,
                            backgroundColor: secondaryBtnBg,
                            foregroundColor: titleColor,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(btnRadius),
                            ),
                          ),
                          child: Text(
                            cancelLabel,
                            textAlign: TextAlign.center,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.poppins(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: SizedBox(
                        height: 48,
                        child: FilledButton(
                          onPressed: () {
                            HapticFeedbackHelper.medium();
                            Navigator.of(context).pop(true);
                          },
                          style: FilledButton.styleFrom(
                            backgroundColor: confirmBg,
                            foregroundColor: confirmFg,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(btnRadius),
                            ),
                          ),
                          child: Text(
                            confirmLabel,
                            textAlign: TextAlign.center,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.poppins(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
