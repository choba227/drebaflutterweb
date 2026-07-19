import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../../core/utils/responsive_helper.dart';
import 'active_ride_tokens.dart';

/// Boutons flottants sur la carte : retour, assistance, SOS, compteur vitesse.
///
/// Retourne des [Positioned] à placer **directement** dans le [Stack] parent
/// (sans calque plein écran) pour ne pas masquer Google Maps sur le web.
class FloatingButtons {
  FloatingButtons._();

  static List<Widget> positionedChildren({
    required BuildContext context,
    required VoidCallback onBack,
    required VoidCallback onAssistance,
    required VoidCallback onSos,
    double? speedKmh,
    double bottomInset = 0,
    bool showSpeedometer = true,
  }) {
    final media = MediaQuery.of(context);
    final top = media.padding.top;
    final side = ActiveRideTokens.sheetHorizontalPadding(context);
    final fab = ActiveRideTokens.mapFabSize(context);
    final compact = ActiveRideTokens.isCompactHeight(context) ||
        ResponsiveHelper.isVerySmallScreen(context);
    final stackGap = compact ? 10.0 : 12.0;
    final speed = speedKmh != null && speedKmh >= 0
        ? speedKmh.round().clamp(0, 999)
        : null;

    // Colonne Assistance/SOS centrée dans la bande carte libre (au-dessus du sheet).
    final columnHeight = fab * 2 + stackGap;
    final freeTop = top + 8;
    final freeBottom = media.size.height - bottomInset;
    final freeHeight = (freeBottom - freeTop).clamp(columnHeight, media.size.height);
    final actionsTop =
        freeTop + ((freeHeight - columnHeight) / 2).clamp(0.0, freeHeight);

    return [
      Positioned(
        top: top + 8,
        left: side,
        child: _RoundMapButton(
          icon: Icons.arrow_back_rounded,
          tooltip: 'Retour',
          size: fab,
          onTap: onBack,
        ),
      ),
      Positioned(
        top: actionsTop,
        right: side,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _RoundMapButton(
              icon: Icons.support_agent_rounded,
              tooltip: 'Assistance',
              size: fab,
              onTap: onAssistance,
            ),
            SizedBox(height: stackGap),
            _RoundMapButton(
              icon: Icons.sos_rounded,
              tooltip: 'SOS',
              size: fab,
              backgroundColor: const Color(0xFFFFEBEE),
              iconColor: ActiveRideTokens.dangerRed,
              onTap: onSos,
            ),
          ],
        ),
      ),
      if (showSpeedometer)
        Positioned(
          left: side,
          bottom: bottomInset + (compact ? 10 : 16),
          child: _Speedometer(
            speedKmh: speed,
            compact: compact,
          ),
        ),
    ];
  }
}

class _RoundMapButton extends StatelessWidget {
  const _RoundMapButton({
    required this.icon,
    required this.onTap,
    required this.size,
    this.tooltip,
    this.iconColor,
    this.backgroundColor,
  });

  final IconData icon;
  final VoidCallback onTap;
  final double size;
  final String? tooltip;
  final Color? iconColor;
  final Color? backgroundColor;

  @override
  Widget build(BuildContext context) {
    final radius = size / 2;
    final bg = backgroundColor ?? Colors.white;
    final child = Material(
      color: bg,
      borderRadius: BorderRadius.circular(radius),
      elevation: 0,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(radius),
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(radius),
            boxShadow: ActiveRideTokens.softShadow(),
            border: backgroundColor != null
                ? Border.all(
                    color: ActiveRideTokens.dangerRed.withValues(alpha: 0.28),
                  )
                : null,
          ),
          child: Icon(
            icon,
            size: size < 46 ? 20 : 22,
            color: iconColor ?? ActiveRideTokens.textPrimary,
          ),
        ),
      ),
    );

    if (tooltip == null) return child;
    return Tooltip(message: tooltip!, child: child);
  }
}

class _Speedometer extends StatelessWidget {
  const _Speedometer({this.speedKmh, this.compact = false});

  final int? speedKmh;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final value = speedKmh ?? 0;
    final progress = (value / 120).clamp(0.0, 1.0);
    final size = compact ? 64.0 : 72.0;
    final ring = compact ? 56.0 : 64.0;

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: Colors.white,
        shape: BoxShape.circle,
        boxShadow: ActiveRideTokens.softShadow(),
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          SizedBox(
            width: ring,
            height: ring,
            child: CircularProgressIndicator(
              value: progress,
              strokeWidth: 4,
              backgroundColor: ActiveRideTokens.line,
              valueColor: AlwaysStoppedAnimation<Color>(
                value > 0
                    ? ActiveRideTokens.safetyGreen
                    : ActiveRideTokens.timelineTrack,
              ),
            ),
          ),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '$value',
                style: GoogleFonts.poppins(
                  fontSize: compact ? 16 : 18,
                  fontWeight: FontWeight.w700,
                  color: ActiveRideTokens.textPrimary,
                  height: 1.1,
                ),
              ),
              Text(
                'km/h',
                style: GoogleFonts.poppins(
                  fontSize: 10,
                  fontWeight: FontWeight.w500,
                  color: ActiveRideTokens.textSecondary,
                  height: 1,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
