import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:cached_network_image/cached_network_image.dart';

import '../theme/app_theme.dart';
import '../utils/haptic_feedback_helper.dart';
import '../utils/responsive_helper.dart';

/// Carte horizontale moderne : avatar (optionnel badge note), nom, sous-titre, bouton appel FAB.
/// Utilisable côté client (chauffeur) ou côté chauffeur (client). Responsive, thème clair/sombre.
class RideContactCard extends StatelessWidget {
  const RideContactCard({
    super.key,
    required this.name,
    this.subtitle,
    this.subtitleHighlight,
    this.phone,
    this.avatarUrl,
    this.rating,
    this.onCall,
  });

  final String name;
  final String? subtitle;
  /// Partie du sous-titre à souligner (ex. plaque) — affichée en accent avec soulignement.
  final String? subtitleHighlight;
  final String? phone;
  final String? avatarUrl;
  final double? rating;
  final VoidCallback? onCall;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final surfaceColor = isDark ? AppTheme.darkSurfaceContainer : Colors.white;
    final titleColor = isDark ? Colors.white : AppTheme.primaryBlack;
    final secondaryColor = isDark ? AppTheme.darkTextSecondary : AppTheme.grey600;
    final accentColor = isDark ? AppTheme.darkAccentYellow : AppTheme.accentGold;
    final hp = ResponsiveHelper.horizontalPadding(context);
    final sp = ResponsiveHelper.spacing(context);
    final br = ResponsiveHelper.borderRadius(context);
    final bodySize = ResponsiveHelper.bodyFontSize(context);
    final titleSize = ResponsiveHelper.subtitleFontSize(context);
    final iconSize = ResponsiveHelper.iconSize(context);

    final canCall = (phone != null && phone!.trim().isNotEmpty) || onCall != null;

    return Container(
      margin: EdgeInsets.symmetric(horizontal: hp),
      padding: EdgeInsets.symmetric(horizontal: hp * 1.2, vertical: sp * 1.4),
      decoration: BoxDecoration(
        color: surfaceColor.withOpacity(0.98),
        borderRadius: BorderRadius.circular(br + 4),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(isDark ? 0.35 : 0.06),
            blurRadius: 20,
            offset: const Offset(0, 4),
          ),
          BoxShadow(
            color: accentColor.withOpacity(0.08),
            blurRadius: 12,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          // Avatar + badge note
          Stack(
            clipBehavior: Clip.none,
            children: [
              Container(
                width: iconSize * 3.2,
                height: iconSize * 3.2,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(br + 2),
                  color: accentColor.withOpacity(0.12),
                  boxShadow: [
                    BoxShadow(
                      color: accentColor.withOpacity(0.15),
                      blurRadius: 10,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(br + 2),
                  child: avatarUrl != null && avatarUrl!.isNotEmpty
                      ? CachedNetworkImage(
                          imageUrl: avatarUrl!,
                          fit: BoxFit.cover,
                          width: iconSize * 3.2,
                          height: iconSize * 3.2,
                          placeholder: (_, __) => Icon(Icons.person_rounded, size: iconSize * 1.6, color: accentColor),
                          errorWidget: (_, __, ___) => Icon(Icons.person_rounded, size: iconSize * 1.6, color: accentColor),
                        )
                      : Icon(Icons.person_rounded, size: iconSize * 1.6, color: accentColor),
                ),
              ),
              if (rating != null && rating! > 0) ...[
                Positioned(
                  right: -4,
                  bottom: -4,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: accentColor,
                      borderRadius: BorderRadius.circular(10),
                      boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.2), blurRadius: 6, offset: const Offset(0, 2))],
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          rating!.toStringAsFixed(1),
                          style: GoogleFonts.poppins(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(width: 3),
                        Icon(Icons.star_rounded, size: 14, color: Colors.white),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
          SizedBox(width: sp * 1.5),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  name,
                  style: GoogleFonts.poppins(
                    fontSize: titleSize + 1,
                    fontWeight: FontWeight.w700,
                    color: titleColor,
                    letterSpacing: -0.2,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                if (subtitle != null && subtitle!.isNotEmpty) ...[
                  SizedBox(height: sp * 0.3),
                  _buildSubtitle(context, subtitle!, subtitleHighlight, secondaryColor, accentColor, bodySize),
                ],
              ],
            ),
          ),
          if (canCall) ...[
            SizedBox(width: sp),
            Material(
              color: accentColor,
              borderRadius: BorderRadius.circular(16),
              elevation: 2,
              shadowColor: accentColor.withOpacity(0.4),
              child: InkWell(
                onTap: () {
                  HapticFeedbackHelper.light();
                  if (onCall != null) {
                    onCall!();
                  } else if (phone != null && phone!.trim().isNotEmpty) {
                    final tel = phone!.replaceAll(RegExp(r'[\s\-\.]'), '');
                    final uri = Uri.parse(tel.startsWith('+') ? 'tel:$tel' : 'tel:$tel');
                    launchUrl(uri);
                  }
                },
                borderRadius: BorderRadius.circular(16),
                child: SizedBox(
                  width: 52,
                  height: 52,
                  child: Icon(Icons.phone_rounded, color: Colors.white, size: 26),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSubtitle(
    BuildContext context,
    String text,
    String? highlight,
    Color secondaryColor,
    Color accentColor,
    double bodySize,
  ) {
    if (highlight == null || highlight.isEmpty || !text.contains(highlight)) {
      return Text(
        text,
        style: GoogleFonts.poppins(fontSize: bodySize - 1, color: secondaryColor),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      );
    }
    final before = text.substring(0, text.indexOf(highlight));
    final after = text.substring(text.indexOf(highlight) + highlight.length);
    return RichText(
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      text: TextSpan(
        style: GoogleFonts.poppins(fontSize: bodySize - 1, color: secondaryColor),
        children: [
          if (before.isNotEmpty) TextSpan(text: before),
          TextSpan(
            text: highlight,
            style: GoogleFonts.poppins(
              fontSize: bodySize - 1,
              color: accentColor,
              fontWeight: FontWeight.w600,
              decoration: TextDecoration.underline,
              decorationColor: accentColor,
            ),
          ),
          if (after.isNotEmpty) TextSpan(text: after),
        ],
      ),
    );
  }
}
