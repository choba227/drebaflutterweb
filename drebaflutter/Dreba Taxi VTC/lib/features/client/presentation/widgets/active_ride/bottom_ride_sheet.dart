import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../../core/utils/haptic_feedback_helper.dart';
import '../../../../../core/utils/responsive_helper.dart';
import 'active_ride_tokens.dart';
import 'action_buttons.dart';
import 'driver_card.dart';
import 'safety_card.dart';
import 'trip_info_card.dart';
import 'trip_timeline.dart';

/// Bottom sheet fixe de la course en cours.
class BottomRideSheet extends StatelessWidget {
  const BottomRideSheet({
    super.key,
    required this.driverName,
    required this.onMasquer,
    required this.onMessage,
    required this.onSafetyTap,
    required this.onAddStop,
    required this.onCancel,
    required this.amountFcfa,
    required this.paymentLabel,
    required this.progress,
    this.driverAvatarUrl,
    this.driverRating,
    this.vehicleLabel,
    this.plate,
    this.unreadCount = 0,
    this.distanceKm,
    this.durationMin,
    this.paymentIcon = Icons.account_balance_wallet_rounded,
    this.pickupTimeLabel,
    this.arrivalTimeLabel,
    this.isCancelling = false,
  });

  final String driverName;
  final String? driverAvatarUrl;
  final double? driverRating;
  final String? vehicleLabel;
  final String? plate;
  final int unreadCount;

  final double? amountFcfa;
  final String paymentLabel;
  final IconData paymentIcon;
  final double? distanceKm;
  final int? durationMin;
  final double progress;
  final String? pickupTimeLabel;
  final String? arrivalTimeLabel;

  final VoidCallback onMasquer;
  final VoidCallback onMessage;
  final VoidCallback onSafetyTap;
  final VoidCallback onAddStop;
  final VoidCallback onCancel;
  final bool isCancelling;

  @override
  Widget build(BuildContext context) {
    final bottomPad = MediaQuery.paddingOf(context).bottom;
    final hp = ActiveRideTokens.sheetHorizontalPadding(context);
    final gap = ActiveRideTokens.sheetSectionGap(context);
    final titleSize = ActiveRideTokens.heroTitleSize(context);
    final subtitleSize = ResponsiveHelper.isVerySmallScreen(context) ? 12.0 : 13.0;
    final maxWidth = ActiveRideTokens.sheetMaxWidth(context);
    final maxHeight =
        MediaQuery.sizeOf(context).height *
        ActiveRideTokens.sheetMaxHeightFactor(context);

    return Align(
      alignment: Alignment.bottomCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: Material(
          color: Colors.transparent,
          child: AnimatedContainer(
            duration: ActiveRideTokens.animDuration,
            curve: ActiveRideTokens.animCurve,
            width: double.infinity,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(ActiveRideTokens.sheetRadius),
              ),
              boxShadow: ActiveRideTokens.softShadow(upward: true),
            ),
            child: SafeArea(
              top: false,
              child: ConstrainedBox(
                constraints: BoxConstraints(maxHeight: maxHeight),
                child: SingleChildScrollView(
                  physics: const BouncingScrollPhysics(),
                  padding: EdgeInsets.fromLTRB(
                    hp,
                    10,
                    hp,
                    12 + bottomPad * 0.15,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(
                        child: Container(
                          width: ActiveRideTokens.dragWidth,
                          height: ActiveRideTokens.dragHeight,
                          decoration: BoxDecoration(
                            color: ActiveRideTokens.timelineTrack,
                            borderRadius: BorderRadius.circular(3),
                          ),
                        ),
                      ),
                      SizedBox(height: gap),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'En course',
                                  style: GoogleFonts.poppins(
                                    fontSize: titleSize,
                                    fontWeight: FontWeight.w700,
                                    color: ActiveRideTokens.textPrimary,
                                    height: 1.1,
                                    letterSpacing: -0.5,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'Vous êtes en route vers votre destination.',
                                  style: GoogleFonts.poppins(
                                    fontSize: subtitleSize,
                                    fontWeight: FontWeight.w400,
                                    color: ActiveRideTokens.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          _MasquerButton(onTap: onMasquer),
                        ],
                      ),
                      SizedBox(height: gap),
                      const Divider(height: 1, color: ActiveRideTokens.line),
                      SizedBox(height: gap),
                      DriverCard(
                        name: driverName,
                        avatarUrl: driverAvatarUrl,
                        rating: driverRating,
                        vehicleLabel: vehicleLabel,
                        plate: plate,
                        unreadCount: unreadCount,
                        onMessage: onMessage,
                      ),
                      SizedBox(height: gap),
                      SafetyCard(onTap: onSafetyTap),
                      SizedBox(height: gap),
                      TripInfoCard(
                        amountFcfa: amountFcfa,
                        paymentLabel: paymentLabel,
                        paymentIcon: paymentIcon,
                        distanceKm: distanceKm,
                        durationMin: durationMin,
                      ),
                      SizedBox(height: gap),
                      TripTimeline(
                        progress: progress,
                        pickupTimeLabel: pickupTimeLabel,
                        arrivalTimeLabel: arrivalTimeLabel,
                      ),
                      SizedBox(height: gap + 4),
                      ActionButtons(
                        onAddStop: onAddStop,
                        onCancel: onCancel,
                        isCancelling: isCancelling,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MasquerButton extends StatelessWidget {
  const _MasquerButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () {
          HapticFeedbackHelper.light();
          onTap();
        },
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Masquer',
                style: GoogleFonts.poppins(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: ActiveRideTokens.textSecondary,
                ),
              ),
              const SizedBox(width: 2),
              Icon(
                Icons.keyboard_arrow_down_rounded,
                size: 22,
                color: ActiveRideTokens.textSecondary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Barre compacte quand le bottom sheet est masqué.
class CollapsedRideBar extends StatelessWidget {
  const CollapsedRideBar({super.key, required this.onExpand});

  final VoidCallback onExpand;

  @override
  Widget build(BuildContext context) {
    final bottomPad = MediaQuery.paddingOf(context).bottom;
    final maxWidth = ActiveRideTokens.sheetMaxWidth(context);
    final sidePad = ActiveRideTokens.sheetHorizontalPadding(context);

    return Align(
      alignment: Alignment.bottomCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: Material(
          color: Colors.transparent,
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              sidePad,
              0,
              sidePad,
              12 + bottomPad * 0.2,
            ),
            child: InkWell(
              onTap: () {
                HapticFeedbackHelper.light();
                onExpand();
              },
              borderRadius: BorderRadius.circular(24),
              child: Ink(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(24),
                  boxShadow: ActiveRideTokens.softShadow(upward: true),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 14,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 36,
                        height: 4,
                        decoration: BoxDecoration(
                          color: ActiveRideTokens.timelineTrack,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.expand_less_rounded,
                            color: ActiveRideTokens.drebaYellow,
                            size: 24,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'En course',
                            style: GoogleFonts.poppins(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              color: ActiveRideTokens.textPrimary,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
