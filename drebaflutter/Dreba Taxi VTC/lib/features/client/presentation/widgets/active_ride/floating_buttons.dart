import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'active_ride_tokens.dart';

/// Boutons flottants sur la carte : retour, assistance, SOS, compteur vitesse.
class FloatingButtons extends StatelessWidget {
  const FloatingButtons({
    super.key,
    required this.onBack,
    required this.onAssistance,
    required this.onSos,
    this.speedKmh,
    this.bottomInset = 0,
  });

  final VoidCallback onBack;
  final VoidCallback onAssistance;
  final VoidCallback onSos;
  final double? speedKmh;
  final double bottomInset;

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    final speed = speedKmh != null && speedKmh! >= 0
        ? speedKmh!.round().clamp(0, 999)
        : null;

    return Stack(
      fit: StackFit.expand,
      children: [
        Positioned(
          top: top + 8,
          left: 16,
          child: _RoundMapButton(
            icon: Icons.arrow_back_rounded,
            tooltip: 'Retour',
            onTap: onBack,
          ),
        ),
        Positioned(
          top: top + 8,
          right: 16,
          child: _RoundMapButton(
            icon: Icons.support_agent_rounded,
            tooltip: 'Assistance',
            onTap: onAssistance,
          ),
        ),
        Positioned(
          top: top + 120,
          right: 16,
          child: _RoundMapButton(
            icon: Icons.sos_rounded,
            tooltip: 'SOS',
            iconColor: ActiveRideTokens.dangerRed,
            onTap: onSos,
          ),
        ),
        Positioned(
          left: 16,
          bottom: bottomInset + 16,
          child: _Speedometer(speedKmh: speed),
        ),
      ],
    );
  }
}

class _RoundMapButton extends StatelessWidget {
  const _RoundMapButton({
    required this.icon,
    required this.onTap,
    this.tooltip,
    this.iconColor,
  });

  final IconData icon;
  final VoidCallback onTap;
  final String? tooltip;
  final Color? iconColor;

  @override
  Widget build(BuildContext context) {
    final child = Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(24),
      elevation: 0,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(24),
        child: Container(
          width: ActiveRideTokens.fabSize,
          height: ActiveRideTokens.fabSize,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(24),
            boxShadow: ActiveRideTokens.softShadow(),
          ),
          child: Icon(
            icon,
            size: 22,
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
  const _Speedometer({this.speedKmh});

  final int? speedKmh;

  @override
  Widget build(BuildContext context) {
    final value = speedKmh ?? 0;
    final progress = (value / 120).clamp(0.0, 1.0);

    return Container(
      width: 72,
      height: 72,
      decoration: BoxDecoration(
        color: Colors.white,
        shape: BoxShape.circle,
        boxShadow: ActiveRideTokens.softShadow(),
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          SizedBox(
            width: 64,
            height: 64,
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
                  fontSize: 18,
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
