import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'active_ride_tokens.dart';

/// Timeline horizontale du trajet avec voiture animée selon [progress] (0..1).
class TripTimeline extends StatelessWidget {
  const TripTimeline({
    super.key,
    required this.progress,
    this.pickupTimeLabel,
    this.arrivalTimeLabel,
    this.centerLabel = 'En cours',
    this.pickupTitle,
    this.arrivalTitle,
  });

  /// Progression réelle du trajet (0 = départ, 1 = arrivée).
  final double progress;
  final String? pickupTimeLabel;
  final String? arrivalTimeLabel;

  /// Libellé central (ex. « En cours », « En approche »).
  final String centerLabel;

  /// Titres des extrémités (sinon « Prise en charge » / « Arrivée prévue »).
  final String? pickupTitle;
  final String? arrivalTitle;

  @override
  Widget build(BuildContext context) {
    final p = progress.clamp(0.0, 1.0);

    return Column(
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final trackWidth = constraints.maxWidth;
            const carSize = 28.0;
            final carLeft = (trackWidth - carSize) * p;

            return SizedBox(
              height: 44,
              child: Stack(
                alignment: Alignment.centerLeft,
                children: [
                  Positioned(
                    left: 0,
                    right: 0,
                    top: 20,
                    child: Container(
                      height: 4,
                      decoration: BoxDecoration(
                        color: ActiveRideTokens.timelineTrack,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  Positioned(
                    left: 0,
                    top: 20,
                    child: AnimatedContainer(
                      duration: ActiveRideTokens.animDuration,
                      curve: ActiveRideTokens.animCurve,
                      width: (trackWidth * p).clamp(4.0, trackWidth),
                      height: 4,
                      decoration: BoxDecoration(
                        color: ActiveRideTokens.drebaYellow,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  Positioned(
                    left: 0,
                    top: 14,
                    child: _Dot(filled: true),
                  ),
                  Positioned(
                    right: 0,
                    top: 14,
                    child: _Dot(filled: p >= 0.98),
                  ),
                  AnimatedPositioned(
                    duration: ActiveRideTokens.animDuration,
                    curve: ActiveRideTokens.animCurve,
                    left: carLeft,
                    top: 6,
                    child: Column(
                      children: [
                        Container(
                          width: carSize,
                          height: carSize,
                          decoration: BoxDecoration(
                            color: ActiveRideTokens.drebaYellow,
                            shape: BoxShape.circle,
                            boxShadow: ActiveRideTokens.softShadow(),
                          ),
                          child: const Icon(
                            Icons.directions_car_filled_rounded,
                            size: 16,
                            color: ActiveRideTokens.textPrimary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        ),
        const SizedBox(height: 4),
        LayoutBuilder(
          builder: (context, constraints) {
            final compactLabels = constraints.maxWidth < 340;
            final leftTitle = pickupTitle ??
                (compactLabels ? 'Départ' : 'Prise en charge');
            final rightTitle = arrivalTitle ??
                (compactLabels ? 'Arrivée' : 'Arrivée prévue');
            return Row(
              children: [
                Expanded(
                  child: _EndpointLabel(
                    title: leftTitle,
                    subtitle: pickupTimeLabel,
                    align: TextAlign.left,
                  ),
                ),
                Expanded(
                  child: Text(
                    centerLabel,
                    textAlign: TextAlign.center,
                    style: GoogleFonts.poppins(
                      fontSize: compactLabels ? 11 : 12,
                      fontWeight: FontWeight.w600,
                      color: ActiveRideTokens.drebaYellow,
                    ),
                  ),
                ),
                Expanded(
                  child: _EndpointLabel(
                    title: rightTitle,
                    subtitle: arrivalTimeLabel,
                    align: TextAlign.right,
                  ),
                ),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _Dot extends StatelessWidget {
  const _Dot({required this.filled});

  final bool filled;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 14,
      height: 14,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: filled ? ActiveRideTokens.drebaYellow : Colors.white,
        border: Border.all(
          color: filled
              ? ActiveRideTokens.drebaYellow
              : ActiveRideTokens.timelineTrack,
          width: 3,
        ),
      ),
    );
  }
}

class _EndpointLabel extends StatelessWidget {
  const _EndpointLabel({
    required this.title,
    required this.align,
    this.subtitle,
  });

  final String title;
  final String? subtitle;
  final TextAlign align;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: align == TextAlign.right
          ? CrossAxisAlignment.end
          : CrossAxisAlignment.start,
      children: [
        Text(
          title,
          textAlign: align,
          style: GoogleFonts.poppins(
            fontSize: 11,
            fontWeight: FontWeight.w500,
            color: ActiveRideTokens.textSecondary,
          ),
        ),
        if (subtitle != null && subtitle!.isNotEmpty)
          Text(
            subtitle!,
            textAlign: align,
            style: GoogleFonts.poppins(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: ActiveRideTokens.textPrimary,
            ),
          ),
      ],
    );
  }
}
