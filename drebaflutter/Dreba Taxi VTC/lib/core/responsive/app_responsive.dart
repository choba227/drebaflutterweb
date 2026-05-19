import 'package:flutter/material.dart';

/// Breakpoints mobile-first alignés avec les formats courants (viewport logique).
/// compact ≤360 | standard ≤430 | large >430
class AppBreakpoints {
  static const double compactMax = 360;
  static const double standardMax = 430;
}

enum ScreenSize { compact, standard, large }

ScreenSize screenSizeForWidth(double w) {
  if (w <= AppBreakpoints.compactMax) return ScreenSize.compact;
  if (w <= AppBreakpoints.standardMax) return ScreenSize.standard;
  return ScreenSize.large;
}

/// Contexte responsive centralisé : largeur, hauteur, orientation, insets (notch, clavier).
class ResponsiveInfo {
  final ScreenSize size;
  final double width;
  final double height;
  final Orientation orientation;
  final EdgeInsets padding;
  final EdgeInsets viewInsets;

  const ResponsiveInfo({
    required this.size,
    required this.width,
    required this.height,
    required this.orientation,
    required this.padding,
    required this.viewInsets,
  });

  bool get isPortrait => orientation == Orientation.portrait;
  bool get isLandscape => orientation == Orientation.landscape;
  bool get hasKeyboard => viewInsets.bottom > 0;
  double get safeTop => padding.top;
  double get safeBottom => padding.bottom;
}

/// Layout switcher : compact / standard / large selon la largeur.
class ResponsiveLayout extends StatelessWidget {
  final Widget Function(BuildContext, ResponsiveInfo) compact;
  final Widget Function(BuildContext, ResponsiveInfo)? standard;
  final Widget Function(BuildContext, ResponsiveInfo)? large;

  const ResponsiveLayout({
    super.key,
    required this.compact,
    this.standard,
    this.large,
  });

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final size = MediaQuery.sizeOf(context);

    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth.isFinite ? constraints.maxWidth : size.width;
        final h = constraints.maxHeight.isFinite ? constraints.maxHeight : size.height;
        final ss = screenSizeForWidth(w);
        final info = ResponsiveInfo(
          size: ss,
          width: w,
          height: h,
          orientation: media.orientation,
          padding: media.padding,
          viewInsets: media.viewInsets,
        );
        switch (ss) {
          case ScreenSize.compact:
            return compact(context, info);
          case ScreenSize.standard:
            return (standard ?? compact)(context, info);
          case ScreenSize.large:
            return (large ?? standard ?? compact)(context, info);
        }
      },
    );
  }
}

/// Helpers spacing / typo / radius adaptés au ScreenSize.
class R {
  static double _base(ScreenSize s) => switch (s) {
        ScreenSize.compact => 8,
        ScreenSize.standard => 10,
        ScreenSize.large => 12,
      };

  static double gap(ResponsiveInfo i, {double mult = 1}) => _base(i.size) * mult;

  static EdgeInsets pad(ResponsiveInfo i, {double all = 1, double h = 0, double v = 0}) {
    if (h == 0 && v == 0) {
      return EdgeInsets.all(gap(i, mult: all));
    }
    return EdgeInsets.symmetric(
      horizontal: gap(i, mult: h),
      vertical: gap(i, mult: v),
    );
  }

  static double radius(ResponsiveInfo i) => switch (i.size) {
        ScreenSize.compact => 12,
        ScreenSize.standard => 14,
        ScreenSize.large => 16,
      };

  static double buttonH(ResponsiveInfo i) => switch (i.size) {
        ScreenSize.compact => 44,
        ScreenSize.standard => 48,
        ScreenSize.large => 52,
      };

  static double inputH(ResponsiveInfo i) => switch (i.size) {
        ScreenSize.compact => 48,
        ScreenSize.standard => 52,
        ScreenSize.large => 56,
      };

  static double titleFontSize(ResponsiveInfo i) => switch (i.size) {
        ScreenSize.compact => 18,
        ScreenSize.standard => 20,
        ScreenSize.large => 22,
      };

  static double bodyFontSize(ResponsiveInfo i) => switch (i.size) {
        ScreenSize.compact => 13.5,
        ScreenSize.standard => 14.5,
        ScreenSize.large => 15.5,
      };

  static double maxContentWidth(ResponsiveInfo i) => switch (i.size) {
        ScreenSize.compact => i.width,
        ScreenSize.standard => 520,
        ScreenSize.large => 640,
      };
}
