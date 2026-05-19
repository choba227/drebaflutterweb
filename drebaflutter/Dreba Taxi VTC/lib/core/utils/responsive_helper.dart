import 'package:flutter/material.dart';

/// Helper class pour gérer la responsivité sur différents types d'écrans
class ResponsiveHelper {
  /// Retourne true si l'écran est petit (mobile)
  static bool isSmallScreen(BuildContext context) {
    return MediaQuery.of(context).size.width < 600;
  }

  /// Retourne true si l'écran est moyen (tablette)
  static bool isMediumScreen(BuildContext context) {
    final width = MediaQuery.of(context).size.width;
    return width >= 600 && width < 1200;
  }

  /// Retourne true si l'écran est large (desktop)
  static bool isLargeScreen(BuildContext context) {
    return MediaQuery.of(context).size.width >= 1200;
  }

  /// Retourne true si l'écran est très petit (petit mobile)
  static bool isVerySmallScreen(BuildContext context) {
    return MediaQuery.of(context).size.width < 360;
  }

  /// Retourne la largeur de l'écran
  static double screenWidth(BuildContext context) {
    return MediaQuery.of(context).size.width;
  }

  /// Retourne la hauteur de l'écran
  static double screenHeight(BuildContext context) {
    return MediaQuery.of(context).size.height;
  }

  /// Retourne le padding horizontal adaptatif
  static double horizontalPadding(BuildContext context) {
    if (isVerySmallScreen(context)) return 12;
    if (isSmallScreen(context)) return 16;
    if (isMediumScreen(context)) return 24;
    return 32;
  }

  /// Retourne le padding vertical adaptatif
  static double verticalPadding(BuildContext context) {
    if (isVerySmallScreen(context)) return 8;
    if (isSmallScreen(context)) return 12;
    if (isMediumScreen(context)) return 16;
    return 20;
  }

  /// Retourne la taille de police adaptative pour les titres
  static double titleFontSize(BuildContext context) {
    if (isVerySmallScreen(context)) return 20;
    if (isSmallScreen(context)) return 24;
    if (isMediumScreen(context)) return 28;
    return 32;
  }

  /// Retourne la taille de police adaptative pour les sous-titres
  static double subtitleFontSize(BuildContext context) {
    if (isVerySmallScreen(context)) return 14;
    if (isSmallScreen(context)) return 16;
    if (isMediumScreen(context)) return 18;
    return 20;
  }

  /// Retourne la taille de police adaptative pour le corps
  static double bodyFontSize(BuildContext context) {
    if (isVerySmallScreen(context)) return 12;
    if (isSmallScreen(context)) return 14;
    if (isMediumScreen(context)) return 16;
    return 16;
  }

  /// Retourne la hauteur adaptative pour les cartes de service
  static double serviceCardHeight(BuildContext context) {
    if (isVerySmallScreen(context)) return 100;
    if (isSmallScreen(context)) return 120;
    if (isMediumScreen(context)) return 140;
    return 160;
  }

  /// Retourne la largeur adaptative pour les cartes de service
  static double serviceCardWidth(BuildContext context) {
    if (isVerySmallScreen(context)) return 80;
    if (isSmallScreen(context)) return 100;
    if (isMediumScreen(context)) return 120;
    return 140;
  }

  /// Retourne la hauteur adaptative pour les cartes
  static double cardHeight(BuildContext context) {
    if (isVerySmallScreen(context)) return 200;
    if (isSmallScreen(context)) return 250;
    if (isMediumScreen(context)) return 300;
    return 350;
  }

  /// Retourne le nombre de colonnes adaptatif pour les grilles
  static int gridColumns(BuildContext context) {
    if (isVerySmallScreen(context)) return 1;
    if (isSmallScreen(context)) return 2;
    if (isMediumScreen(context)) return 3;
    return 4;
  }

  /// Retourne l'espacement adaptatif
  static double spacing(BuildContext context, {double small = 8, double medium = 12, double large = 16}) {
    if (isVerySmallScreen(context)) return small;
    if (isSmallScreen(context)) return medium;
    return large;
  }

  /// Retourne la taille d'icône adaptative
  static double iconSize(BuildContext context, {double small = 20, double medium = 24, double large = 28}) {
    if (isVerySmallScreen(context)) return small;
    if (isSmallScreen(context)) return medium;
    return large;
  }

  /// Retourne le border radius adaptatif
  static double borderRadius(BuildContext context) {
    if (isVerySmallScreen(context)) return 8;
    if (isSmallScreen(context)) return 12;
    return 16;
  }

  /// Retourne la hauteur de la bottom navigation bar adaptative
  static double bottomNavHeight(BuildContext context) {
    if (isVerySmallScreen(context)) return 60;
    if (isSmallScreen(context)) return 70;
    return 80;
  }

  /// Retourne le padding de la bottom navigation bar adaptatif
  static EdgeInsets bottomNavPadding(BuildContext context) {
    if (isVerySmallScreen(context)) {
      return const EdgeInsets.symmetric(horizontal: 4, vertical: 4);
    }
    if (isSmallScreen(context)) {
      return const EdgeInsets.symmetric(horizontal: 8, vertical: 8);
    }
    return const EdgeInsets.symmetric(horizontal: 16, vertical: 12);
  }

  /// Retourne la hauteur adaptative pour les cartes de map
  static double mapCardHeight(BuildContext context) {
    if (isVerySmallScreen(context)) return 180;
    if (isSmallScreen(context)) return 200;
    if (isMediumScreen(context)) return 250;
    return 300;
  }

  /// Retourne le max width adaptatif pour les conteneurs
  static double maxContentWidth(BuildContext context) {
    if (isSmallScreen(context)) return double.infinity;
    if (isMediumScreen(context)) return 800;
    return 1200;
  }

  /// Retourne une liste d'ombres adaptatives pour les cartes
  static List<BoxShadow> cardShadows(BuildContext context) {
    return [
      BoxShadow(
        color: Colors.black.withValues(alpha: 0.04),
        blurRadius: isVerySmallScreen(context) ? 8 : isSmallScreen(context) ? 12 : 16,
        offset: Offset(0, isVerySmallScreen(context) ? 2 : isSmallScreen(context) ? 4 : 6),
        spreadRadius: 0,
      ),
      BoxShadow(
        color: Colors.black.withValues(alpha: 0.02),
        blurRadius: isVerySmallScreen(context) ? 4 : isSmallScreen(context) ? 6 : 8,
        offset: Offset(0, isVerySmallScreen(context) ? 1 : isSmallScreen(context) ? 2 : 3),
        spreadRadius: 0,
      ),
    ];
  }

  /// Retourne une liste d'ombres adaptatives pour les boutons
  static List<BoxShadow> buttonShadows(BuildContext context) {
    return [
      BoxShadow(
        color: Colors.black.withValues(alpha: 0.08),
        blurRadius: isVerySmallScreen(context) ? 6 : isSmallScreen(context) ? 10 : 14,
        offset: Offset(0, isVerySmallScreen(context) ? 2 : isSmallScreen(context) ? 3 : 4),
        spreadRadius: 0,
      ),
    ];
  }

  /// Retourne une liste d'ombres adaptatives pour les éléments élevés
  static List<BoxShadow> elevatedShadows(BuildContext context) {
    return [
      BoxShadow(
        color: Colors.black.withValues(alpha: 0.06),
        blurRadius: isVerySmallScreen(context) ? 10 : isSmallScreen(context) ? 16 : 24,
        offset: Offset(0, isVerySmallScreen(context) ? 4 : isSmallScreen(context) ? 6 : 8),
        spreadRadius: 0,
      ),
      BoxShadow(
        color: Colors.black.withValues(alpha: 0.03),
        blurRadius: isVerySmallScreen(context) ? 5 : isSmallScreen(context) ? 8 : 12,
        offset: Offset(0, isVerySmallScreen(context) ? 2 : isSmallScreen(context) ? 3 : 4),
        spreadRadius: 0,
      ),
    ];
  }

  /// Retourne l'épaisseur de bordure adaptative
  static double borderWidth(BuildContext context, {double thin = 1.0, double medium = 1.5, double thick = 2.0}) {
    if (isVerySmallScreen(context)) return thin;
    if (isSmallScreen(context)) return medium;
    return thick;
  }

  /// Retourne l'espacement entre les sections
  static double sectionSpacing(BuildContext context) {
    if (isVerySmallScreen(context)) return 16;
    if (isSmallScreen(context)) return 24;
    if (isMediumScreen(context)) return 32;
    return 40;
  }

  /// Retourne l'espacement entre les éléments dans une section
  static double itemSpacing(BuildContext context) {
    if (isVerySmallScreen(context)) return 8;
    if (isSmallScreen(context)) return 12;
    if (isMediumScreen(context)) return 16;
    return 20;
  }

  /// Retourne le padding interne des cartes
  static EdgeInsets cardPadding(BuildContext context) {
    final h = horizontalPadding(context);
    final v = verticalPadding(context);
    if (isVerySmallScreen(context)) {
      return EdgeInsets.symmetric(horizontal: h * 0.8, vertical: v * 0.8);
    }
    if (isSmallScreen(context)) {
      return EdgeInsets.symmetric(horizontal: h * 0.9, vertical: v * 0.9);
    }
    return EdgeInsets.all(h);
  }

  /// Retourne le padding interne des conteneurs
  static EdgeInsets containerPadding(BuildContext context) {
    final h = horizontalPadding(context);
    final v = verticalPadding(context);
    return EdgeInsets.symmetric(horizontal: h, vertical: v);
  }

  /// Retourne le margin entre les cartes
  static EdgeInsets cardMargin(BuildContext context) {
    final h = horizontalPadding(context);
    final v = verticalPadding(context);
    if (isVerySmallScreen(context)) {
      return EdgeInsets.symmetric(horizontal: h * 0.5, vertical: v * 0.5);
    }
    return EdgeInsets.symmetric(horizontal: h * 0.75, vertical: v * 0.75);
  }

  /// Retourne la hauteur adaptative pour les images
  static double imageHeight(BuildContext context, {double small = 120, double medium = 160, double large = 200}) {
    if (isVerySmallScreen(context)) return small;
    if (isSmallScreen(context)) return medium;
    return large;
  }

  /// Retourne la largeur adaptative pour les images
  static double imageWidth(BuildContext context, {double small = 120, double medium = 160, double large = 200}) {
    if (isVerySmallScreen(context)) return small;
    if (isSmallScreen(context)) return medium;
    return large;
  }

  /// Fractions du DraggableScrollableSheet (peek, demi, plein)
  static double sheetMinFraction(BuildContext context) {
    if (isMediumScreen(context) || isLargeScreen(context)) return 0.35;
    if (isVerySmallScreen(context)) return 0.25;
    return 0.28;
  }

  static double sheetInitialFraction(BuildContext context) {
    if (isMediumScreen(context) || isLargeScreen(context)) return 0.5;
    if (isVerySmallScreen(context)) return 0.48;
    return 0.52;
  }

  static double sheetMaxFraction(BuildContext context) {
    if (isMediumScreen(context) || isLargeScreen(context)) return 0.9;
    if (isVerySmallScreen(context)) return 0.95;
    return 0.92;
  }

  /// Hauteur du bouton principal (CTA)
  static double primaryButtonHeight(BuildContext context) {
    if (isVerySmallScreen(context)) return 48;
    if (isSmallScreen(context)) return 52;
    return 56;
  }

  /// Scroll padding pour les champs (éviter que le clavier cache le focus)
  static double scrollPaddingBottom(BuildContext context) {
    if (isVerySmallScreen(context)) return 100;
    if (isSmallScreen(context)) return 120;
    return 140;
  }
}
