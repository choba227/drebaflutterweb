import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../providers/locale_provider.dart';
import '../theme/app_theme.dart';
import '../utils/haptic_feedback_helper.dart';
import '../l10n/safe_app_localizations.dart';

/// Bouton raccourci langue dans le header : ouvre un menu ou la page paramètres (section langue).
/// Permet de changer la langue (FR, EN, HA, AR) sans casser les pages.
class LanguageShortcutButton extends ConsumerWidget {
  const LanguageShortcutButton({
    super.key,
    this.iconSize,
    this.padding,
    this.showPopupOnly = true,
  });

  final double? iconSize;
  final EdgeInsets? padding;
  /// Si true, affiche un popup menu sur place. Si false, navigue vers paramètres.
  final bool showPopupOnly;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final size = iconSize ?? 24.0;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final iconColor = isDark ? AppTheme.darkAccentYellow : AppTheme.primaryBlack;
    final currentLocale = ref.watch(localeProvider)?.languageCode ?? 'fr';
    final l10n = safeAppLocalizations(context);

    return IconButton(
      icon: Icon(Icons.language, size: size, color: iconColor),
      onPressed: () {
        HapticFeedbackHelper.light();
        if (showPopupOnly) {
          _showLanguageMenu(context, ref, currentLocale, l10n);
        } else {
          context.push('/settings');
        }
      },
      tooltip: l10n.settingsChooseLanguage,
      padding: padding ?? EdgeInsets.zero,
      constraints: BoxConstraints(
        minWidth: size + 16,
        minHeight: size + 16,
      ),
    );
  }

  void _showLanguageMenu(
    BuildContext context,
    WidgetRef ref,
    String currentCode,
    AppLocalizations l10n,
  ) {
    final options = [
      ('fr', l10n.languageFrench),
      ('en', l10n.languageEnglish),
      ('ha', l10n.languageHausa),
      ('ar', l10n.languageArabic),
    ];
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        decoration: BoxDecoration(
          color: Theme.of(ctx).scaffoldBackgroundColor,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
        ),
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                l10n.settingsChooseLanguage,
                style: Theme.of(ctx).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
              ),
              const SizedBox(height: 8),
              ...options.map((e) {
                final code = e.$1;
                final label = e.$2;
                final selected = currentCode == code;
                return ListTile(
                  leading: Icon(
                    selected ? Icons.check_circle : Icons.circle_outlined,
                    color: selected ? AppTheme.accentGold : null,
                    size: 22,
                  ),
                  title: Text(label),
                  onTap: () {
                    Navigator.pop(ctx);
                    final notifier = ref.read(localeProvider.notifier);
                    final selectedCode = code;
                    SchedulerBinding.instance.addPostFrameCallback((_) {
                      notifier.setLanguageCode(selectedCode);
                    });
                  },
                );
              }),
            ],
          ),
        ),
      ),
    );
  }
}
