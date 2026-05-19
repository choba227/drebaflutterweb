import 'package:flutter/material.dart';

/// Texte qui évite l'overflow : scaleDown ou ellipsis selon le cas.
class AdaptiveText extends StatelessWidget {
  final String text;
  final TextStyle? style;
  final int? maxLines;
  final TextOverflow overflow;
  final TextAlign? textAlign;
  final bool softWrap;
  final bool fitWidth;

  const AdaptiveText(
    this.text, {
    super.key,
    this.style,
    this.maxLines = 1,
    this.overflow = TextOverflow.ellipsis,
    this.textAlign,
    this.softWrap = true,
    this.fitWidth = false,
  });

  @override
  Widget build(BuildContext context) {
    final child = Text(
      text,
      style: style,
      maxLines: maxLines,
      overflow: overflow,
      textAlign: textAlign,
      softWrap: softWrap,
    );
    if (fitWidth && maxLines == 1) {
      return FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: child,
      );
    }
    return child;
  }
}

/// Padding horizontal adaptatif basé sur la largeur d'écran.
double adaptiveHorizontalPadding(BuildContext context) {
  final w = MediaQuery.sizeOf(context).width;
  if (w < 360) return 12;
  if (w < 400) return 16;
  if (w < 430) return 20;
  return 24;
}

/// Contraintes max pour contenu centré (éviter débordement).
double adaptiveMaxContentWidth(BuildContext context) {
  final w = MediaQuery.sizeOf(context).width;
  return w < 400 ? w - 24 : (w < 520 ? 400.0 : 520);
}
