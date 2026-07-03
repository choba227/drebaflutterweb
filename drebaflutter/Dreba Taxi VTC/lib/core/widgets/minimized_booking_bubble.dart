import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

import '../utils/booking_navigation_helper.dart';
import '../providers/app_providers.dart';
import '../theme/app_theme.dart';
import '../utils/responsive_helper.dart';

/// Bulle compacte affichée quand le client quitte la page publication/suivi.
/// Redirige vers la salle d'attente (BookingPublicationPage) ou la page course en cours (ActiveRidePage).
/// Responsive : padding, typo et espacements s'adaptent à la taille d'écran.
class MinimizedBookingBubble extends ConsumerWidget {
  const MinimizedBookingBubble({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(minimizedBookingBubbleProvider);

    if (data == null || data.bookingId.isEmpty) {
      return const SizedBox.shrink();
    }

    final isActiveRide =
        data.status == 'accepted' || data.status == 'in_progress';

    final hp = ResponsiveHelper.horizontalPadding(context);
    final vp = ResponsiveHelper.verticalPadding(context);
    final sp = ResponsiveHelper.spacing(context);
    final br = ResponsiveHelper.borderRadius(context);
    final iconSize = ResponsiveHelper.iconSize(context);
    final titleSize = ResponsiveHelper.bodyFontSize(context) + 1;
    final subtitleSize = ResponsiveHelper.bodyFontSize(context) - 1;
    final bottomNavH = ResponsiveHelper.bottomNavHeight(context);
    final safeBottom = MediaQuery.of(context).padding.bottom;

    return Positioned(
      right: hp,
      bottom: safeBottom + bottomNavH + vp,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () {
            ref.read(minimizedBookingBubbleProvider.notifier).set(null);
            if (isActiveRide) {
              final route =
                  BookingNavigationHelper.isInActiveRidePhaseFromStatus(
                          data.rideStatus)
                      ? '${BookingNavigationHelper.activeRidePrefix}/${data.bookingId}'
                      : '${BookingNavigationHelper.waitingDriverPrefix}/${data.bookingId}';
              context.push(route);
            } else {
              context.push('/driver-selection/${data.bookingId}');
            }
          },
          borderRadius: BorderRadius.circular(br * 2),
          child: Container(
            padding: EdgeInsets.symmetric(horizontal: hp, vertical: vp),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(br * 2),
              boxShadow: [
                BoxShadow(
                  color: AppTheme.primaryBlack.withValues(alpha: 0.12),
                  blurRadius: 20,
                  offset: const Offset(0, 8),
                  spreadRadius: 0,
                ),
                BoxShadow(
                  color: AppTheme.accentGold.withValues(alpha: 0.25),
                  blurRadius: 16,
                  offset: const Offset(0, 4),
                  spreadRadius: -2,
                ),
              ],
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: isActiveRide
                    ? [
                        const Color(0xFF1A1A1A),
                        const Color(0xFF2D2D2D),
                      ]
                    : [
                        AppTheme.primaryWhite,
                        AppTheme.grey50,
                      ],
              ),
              border: Border.all(
                color: isActiveRide
                    ? AppTheme.accentGold.withValues(alpha: 0.4)
                    : AppTheme.accentGold.withValues(alpha: 0.35),
                width: 1.2,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: EdgeInsets.all(sp),
                  decoration: BoxDecoration(
                    color: isActiveRide
                        ? AppTheme.accentGold.withValues(alpha: 0.2)
                        : AppTheme.accentGold.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(br + 2),
                  ),
                  child: Icon(
                    isActiveRide
                        ? Icons.directions_car_rounded
                        : Icons.hourglass_top_rounded,
                    color: AppTheme.accentGold,
                    size: iconSize,
                  ),
                ),
                SizedBox(width: sp),
                Flexible(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        isActiveRide ? 'Course en cours' : 'En attente',
                        style: GoogleFonts.poppins(
                          fontSize: titleSize,
                          fontWeight: FontWeight.w700,
                          color: isActiveRide
                              ? AppTheme.primaryWhite
                              : AppTheme.primaryBlack,
                          letterSpacing: -0.2,
                        ),
                        overflow: TextOverflow.ellipsis,
                        maxLines: 1,
                      ),
                      SizedBox(height: sp * 0.25),
                      Text(
                        isActiveRide
                            ? 'Suivre ma course'
                            : 'Retour à la salle d\'attente',
                        style: GoogleFonts.poppins(
                          fontSize: subtitleSize.clamp(10.0, 14.0),
                          fontWeight: FontWeight.w500,
                          color: isActiveRide
                              ? AppTheme.grey400
                              : AppTheme.grey600,
                        ),
                        overflow: TextOverflow.ellipsis,
                        maxLines: 1,
                      ),
                    ],
                  ),
                ),
                SizedBox(width: sp * 0.75),
                Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: () {
                      ref.read(minimizedBookingBubbleProvider.notifier).set(null);
                    },
                    borderRadius: BorderRadius.circular(br),
                    child: Container(
                      padding: EdgeInsets.all(sp * 0.75),
                      child: Icon(
                        Icons.close_rounded,
                        color: isActiveRide
                            ? AppTheme.grey400
                            : AppTheme.grey600,
                        size: iconSize - 2,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
