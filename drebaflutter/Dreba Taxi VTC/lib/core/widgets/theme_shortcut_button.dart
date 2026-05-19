import 'package:flutter/material.dart';
import '../providers/theme_provider.dart';
import '../theme/app_theme.dart';
import '../utils/haptic_feedback_helper.dart';

/// Bouton raccourci thème pour le header : cycle light / dark / system.
/// Utilise ValueListenableBuilder pour ne reconstruire que l’icône (fluide).
class ThemeShortcutButton extends StatelessWidget {
  const ThemeShortcutButton({
    super.key,
    this.iconSize,
    this.padding,
  });

  final double? iconSize;
  final EdgeInsets? padding;

  @override
  Widget build(BuildContext context) {
    final size = iconSize ?? 24.0;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final iconColor = isDark ? AppTheme.darkAccentYellow : AppTheme.accentGold;

    return ValueListenableBuilder<ThemeMode>(
      valueListenable: themeModeNotifier,
      builder: (_, ThemeMode mode, __) {
        final icon = switch (mode) {
          ThemeMode.light => Icons.dark_mode_outlined,
          ThemeMode.dark => Icons.light_mode_outlined,
          ThemeMode.system => Icons.brightness_auto_outlined,
        };
        return IconButton(
          icon: Icon(icon, size: size, color: iconColor),
          onPressed: () {
            HapticFeedbackHelper.light();
            cycleTheme();
          },
          tooltip: _tooltip(mode),
          padding: padding ?? EdgeInsets.zero,
          constraints: BoxConstraints(
            minWidth: size + 16,
            minHeight: size + 16,
          ),
        );
      },
    );
  }

  String _tooltip(ThemeMode mode) {
    switch (mode) {
      case ThemeMode.light:
        return 'Passer en sombre';
      case ThemeMode.dark:
        return 'Passer en clair';
      case ThemeMode.system:
        return 'Thème système';
    }
  }
}
