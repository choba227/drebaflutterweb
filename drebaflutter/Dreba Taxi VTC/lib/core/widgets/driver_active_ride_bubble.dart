import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

import '../models/booking_model.dart';
import '../providers/app_providers.dart';
import '../services/firestore_service.dart';
import '../theme/app_theme.dart';
import '../utils/responsive_helper.dart';

/// Synchronise la bulle chauffeur avec les courses actives (accepted / in_progress).
class DriverActiveRideBubbleSync extends ConsumerStatefulWidget {
  final String driverId;

  const DriverActiveRideBubbleSync({super.key, required this.driverId});

  @override
  ConsumerState<DriverActiveRideBubbleSync> createState() => _DriverActiveRideBubbleSyncState();
}

class _DriverActiveRideBubbleSyncState extends ConsumerState<DriverActiveRideBubbleSync> {
  StreamSubscription<List<Booking>>? _sub;

  @override
  void initState() {
    super.initState();
    _sub = FirestoreService().watchDriverBookings(widget.driverId).listen((list) {
      final active = list
          .where((b) => b.status == 'accepted' || b.status == 'in_progress')
          .toList();
      ref.read(driverActiveRideBubbleProvider.notifier).set(
            active.isNotEmpty && active.first.bookingId != null
                ? active.first.bookingId
                : null,
          );
    });
  }

  @override
  void didUpdateWidget(DriverActiveRideBubbleSync oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.driverId != widget.driverId) {
      _sub?.cancel();
      _sub = FirestoreService().watchDriverBookings(widget.driverId).listen((list) {
        final active = list
            .where((b) => b.status == 'accepted' || b.status == 'in_progress')
            .toList();
        ref.read(driverActiveRideBubbleProvider.notifier).set(
              active.isNotEmpty && active.first.bookingId != null
                  ? active.first.bookingId
                  : null,
            );
      });
    }
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}

/// Bulle raccourci chauffeur : affichée quand une course active est en cours.
/// Permet de revenir à la page course active sans rester bloqué sur le dashboard.
class DriverActiveRideBubble extends ConsumerWidget {
  const DriverActiveRideBubble({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bookingId = ref.watch(driverActiveRideBubbleProvider);

    if (bookingId == null || bookingId.isEmpty) {
      return const SizedBox.shrink();
    }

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
            context.push('/driver-active-ride/$bookingId');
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
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color(0xFF1A1A1A),
                  Color(0xFF2D2D2D),
                ],
              ),
              border: Border.all(
                color: AppTheme.accentGold.withValues(alpha: 0.4),
                width: 1.2,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: EdgeInsets.all(sp),
                  decoration: BoxDecoration(
                    color: AppTheme.accentGold.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(br + 2),
                  ),
                  child: Icon(
                    Icons.directions_car_rounded,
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
                        'Course en cours',
                        style: GoogleFonts.poppins(
                          fontSize: titleSize,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.primaryWhite,
                          letterSpacing: -0.2,
                        ),
                        overflow: TextOverflow.ellipsis,
                        maxLines: 1,
                      ),
                      SizedBox(height: sp * 0.25),
                      Text(
                        'Continuer et terminer la course',
                        style: GoogleFonts.poppins(
                          fontSize: subtitleSize.clamp(10.0, 14.0),
                          fontWeight: FontWeight.w500,
                          color: AppTheme.grey400,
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
                      ref.read(driverActiveRideBubbleProvider.notifier).set(null);
                    },
                    borderRadius: BorderRadius.circular(br),
                    child: Container(
                      padding: EdgeInsets.all(sp * 0.75),
                      child: Icon(
                        Icons.close_rounded,
                        color: AppTheme.grey400,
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
