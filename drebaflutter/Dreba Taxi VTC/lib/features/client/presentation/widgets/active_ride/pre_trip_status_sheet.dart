import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../../core/utils/haptic_feedback_helper.dart';
import '../../../../../core/utils/responsive_helper.dart';
import '../../../../../core/widgets/pickup_wait_countdown_banner.dart';
import 'active_ride_tokens.dart';
import 'driver_card.dart';
import 'safety_card.dart';
import 'trip_info_card.dart';
import 'trip_timeline.dart';

/// Mode d’affichage du sheet pré-course (approche / arrivée chauffeur).
enum PreTripSheetMode { approaching, arrived }

/// Bottom sheet pré-pickup, aligné visuellement sur [BottomRideSheet].
class PreTripStatusSheet extends StatelessWidget {
  const PreTripStatusSheet({
    super.key,
    required this.mode,
    required this.driverName,
    required this.onMasquer,
    required this.onMessage,
    required this.onSafetyTap,
    required this.onShare,
    required this.onCancel,
    this.driverAvatarUrl,
    this.driverRating,
    this.vehicleLabel,
    this.plate,
    this.unreadCount = 0,
    this.amountFcfa,
    this.paymentLabel = 'Paiement',
    this.paymentIcon = Icons.account_balance_wallet_rounded,
    this.distanceKm,
    this.durationMin,
    this.progress = 0.5,
    this.pickupTimeLabel,
    this.arrivalTimeLabel,
    this.isCancelling = false,
    this.arrivedAt,
    this.onComingOut,
    this.isNotifyingComingOut = false,
    this.graceBanner,
  });

  final PreTripSheetMode mode;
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
  final VoidCallback onShare;
  final VoidCallback onCancel;
  final bool isCancelling;

  /// Compte à rebours d’attente (mode arrivé).
  final DateTime? arrivedAt;
  final VoidCallback? onComingOut;
  final bool isNotifyingComingOut;

  /// Bannière délai d’annulation (mode approche).
  final Widget? graceBanner;

  bool get _isArrived => mode == PreTripSheetMode.arrived;

  @override
  Widget build(BuildContext context) {
    final bottomPad = MediaQuery.paddingOf(context).bottom;
    final hp = ActiveRideTokens.sheetHorizontalPadding(context);
    final gap = ActiveRideTokens.sheetSectionGap(context);
    final titleSize = ActiveRideTokens.heroTitleSize(context);
    final subtitleSize =
        ResponsiveHelper.isVerySmallScreen(context) ? 12.0 : 13.0;
    final maxWidth = ActiveRideTokens.sheetMaxWidth(context);
    final maxHeight = MediaQuery.sizeOf(context).height *
        ActiveRideTokens.sheetMaxHeightFactor(context);

    final title = _isArrived
        ? 'Votre chauffeur vous attend'
        : 'Votre chauffeur arrive';
    final subtitle = _isArrived
        ? 'Votre chauffeur $driverName vous attend au point de départ.'
        : (durationMin != null
            ? 'Arrivée estimée dans $durationMin min.'
            : 'Suivi en direct jusqu’à votre prise en charge.');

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
                                  title,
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
                                  subtitle,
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
                      if (_isArrived) ...[
                        SizedBox(height: gap),
                        PickupWaitCountdownBanner(
                          arrivedAt: arrivedAt,
                          prominent: true,
                        ),
                        SizedBox(height: gap),
                        _ComingOutButton(
                          onTap: onComingOut,
                          isLoading: isNotifyingComingOut,
                        ),
                      ] else ...[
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
                          centerLabel: 'En approche',
                          pickupTitle: ResponsiveHelper.isVerySmallScreen(
                                  context)
                              ? 'Chauffeur'
                              : 'Position chauffeur',
                          arrivalTitle: ResponsiveHelper.isVerySmallScreen(
                                  context)
                              ? 'Pickup'
                              : 'Prise en charge',
                        ),
                        if (graceBanner != null) ...[
                          SizedBox(height: gap),
                          graceBanner!,
                        ],
                      ],
                      SizedBox(height: gap + 4),
                      PreTripActionButtons(
                        onShare: onShare,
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

/// Barre compacte quand le sheet pré-course est masqué.
class CollapsedPreTripBar extends StatelessWidget {
  const CollapsedPreTripBar({
    super.key,
    required this.mode,
    required this.onExpand,
  });

  final PreTripSheetMode mode;
  final VoidCallback onExpand;

  @override
  Widget build(BuildContext context) {
    final bottomPad = MediaQuery.paddingOf(context).bottom;
    final maxWidth = ActiveRideTokens.sheetMaxWidth(context);
    final sidePad = ActiveRideTokens.sheetHorizontalPadding(context);
    final label = mode == PreTripSheetMode.arrived
        ? 'Chauffeur vous attend'
        : 'Chauffeur en approche';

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
                          const Icon(
                            Icons.expand_less_rounded,
                            color: ActiveRideTokens.drebaYellow,
                            size: 24,
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              label,
                              style: GoogleFonts.poppins(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                color: ActiveRideTokens.textPrimary,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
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

/// Boutons bas : partager + annuler (miroir d’[ActionButtons]).
class PreTripActionButtons extends StatelessWidget {
  const PreTripActionButtons({
    super.key,
    required this.onShare,
    required this.onCancel,
    this.isCancelling = false,
  });

  final VoidCallback onShare;
  final VoidCallback onCancel;
  final bool isCancelling;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final stackVertically =
        width < 380 || ResponsiveHelper.isVerySmallScreen(context);
    final buttonHeight =
        ResponsiveHelper.isVerySmallScreen(context) ? 48.0 : 52.0;
    final shareLabel = width < 340 ? 'Partager' : 'Partager mon trajet';
    final cancelLabel = isCancelling
        ? 'Annulation...'
        : (width < 340 ? 'Annuler' : 'Annuler la course');

    final shareButton = SizedBox(
      height: buttonHeight,
      width: stackVertically ? double.infinity : null,
      child: OutlinedButton.icon(
        onPressed: onShare,
        icon: const Icon(Icons.share_rounded, size: 20),
        label: Text(
          shareLabel,
          style: GoogleFonts.poppins(
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        style: OutlinedButton.styleFrom(
          foregroundColor: ActiveRideTokens.textPrimary,
          backgroundColor: Colors.white,
          side: const BorderSide(color: ActiveRideTokens.line, width: 1.5),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(ActiveRideTokens.softRadius),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 10),
        ),
      ),
    );

    final cancelButton = SizedBox(
      height: buttonHeight,
      width: stackVertically ? double.infinity : null,
      child: FilledButton.icon(
        onPressed: isCancelling ? null : onCancel,
        icon: isCancelling
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              )
            : const Icon(Icons.close_rounded, size: 20),
        label: Text(
          cancelLabel,
          style: GoogleFonts.poppins(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: Colors.white,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        style: FilledButton.styleFrom(
          backgroundColor: ActiveRideTokens.dangerRed,
          disabledBackgroundColor:
              ActiveRideTokens.dangerRed.withValues(alpha: 0.5),
          foregroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(ActiveRideTokens.softRadius),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 10),
        ),
      ),
    );

    if (stackVertically) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          shareButton,
          const SizedBox(height: 10),
          cancelButton,
        ],
      );
    }

    return Row(
      children: [
        Expanded(child: shareButton),
        const SizedBox(width: 12),
        Expanded(child: cancelButton),
      ],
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
              const Icon(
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

class _ComingOutButton extends StatelessWidget {
  const _ComingOutButton({
    required this.onTap,
    required this.isLoading,
  });

  final VoidCallback? onTap;
  final bool isLoading;

  @override
  Widget build(BuildContext context) {
    final buttonHeight =
        ResponsiveHelper.isVerySmallScreen(context) ? 50.0 : 54.0;
    return SizedBox(
      height: buttonHeight,
      width: double.infinity,
      child: FilledButton.icon(
        onPressed: isLoading ? null : onTap,
        icon: isLoading
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: ActiveRideTokens.textPrimary,
                ),
              )
            : const Icon(Icons.directions_walk_rounded, size: 22),
        label: Text(
          'Je sors',
          style: GoogleFonts.poppins(
            fontSize: 15,
            fontWeight: FontWeight.w700,
            color: ActiveRideTokens.textPrimary,
          ),
        ),
        style: FilledButton.styleFrom(
          backgroundColor: ActiveRideTokens.drebaYellow,
          disabledBackgroundColor:
              ActiveRideTokens.drebaYellow.withValues(alpha: 0.55),
          foregroundColor: ActiveRideTokens.textPrimary,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(ActiveRideTokens.softRadius),
          ),
        ),
      ),
    );
  }
}
