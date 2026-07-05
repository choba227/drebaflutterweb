import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../core/services/frequent_places_service.dart';
import '../../../../core/services/saved_places_service.dart';
import '../../../../core/services/search_history_service.dart';
import '../../../../core/theme/app_theme.dart';

/// Pastilles favoris, lieux fréquents et recherches récentes (étape 1 réservation).
/// Scroll horizontal isolé : ne déclenche pas le repli du panneau ni la carte.
class ReservationQuickPlacesRow extends StatelessWidget {
  const ReservationQuickPlacesRow({
    super.key,
    required this.savedPlaces,
    required this.frequentPlace,
    required this.recentSearches,
    required this.onSelect,
    this.maxVisible = 6,
  });

  final List<SavedPlace> savedPlaces;
  final FrequentPlace? frequentPlace;
  final List<SearchHistoryEntry> recentSearches;
  final void Function({
    required String address,
    required double latitude,
    required double longitude,
    required bool asPickup,
  }) onSelect;
  final int maxVisible;

  @override
  Widget build(BuildContext context) {
    final chips = <_QuickChipData>[];

    for (final p in savedPlaces.take(3)) {
      chips.add(_QuickChipData(
        label: p.name,
        icon: _iconForPlaceType(p.placeType),
        address: p.address,
        lat: p.latitude,
        lng: p.longitude,
        tint: AppTheme.accentGold,
      ));
    }

    final freq = frequentPlace;
    if (freq != null &&
        !chips.any((c) =>
            c.address.toLowerCase() == freq.address.toLowerCase())) {
      chips.add(_QuickChipData(
        label: _shortLabel(freq.address),
        icon: Icons.history_rounded,
        address: freq.address,
        lat: freq.latitude,
        lng: freq.longitude,
        tint: AppTheme.primaryOrange,
      ));
    }

    for (final r in recentSearches) {
      if (chips.length >= maxVisible) break;
      if (chips.any(
          (c) => c.address.toLowerCase() == r.address.toLowerCase())) {
        continue;
      }
      chips.add(_QuickChipData(
        label: _shortLabel(r.address),
        icon: Icons.schedule_rounded,
        address: r.address,
        lat: r.latitude,
        lng: r.longitude,
        tint: AppTheme.grey700,
      ));
    }

    if (chips.isEmpty) return const SizedBox.shrink();

    final isDark = Theme.of(context).brightness == Brightness.dark;

    return NotificationListener<ScrollNotification>(
      onNotification: (_) => true,
      child: ScrollConfiguration(
        behavior: ScrollConfiguration.of(context).copyWith(
          dragDevices: {
            PointerDeviceKind.touch,
            PointerDeviceKind.mouse,
            PointerDeviceKind.trackpad,
          },
        ),
        child: SizedBox(
          height: 36,
          child: ListView.separated(
            primary: false,
            scrollDirection: Axis.horizontal,
            physics: const ClampingScrollPhysics(),
            itemCount: chips.length.clamp(0, maxVisible),
            separatorBuilder: (_, __) => const SizedBox(width: 8),
            itemBuilder: (context, i) {
              final c = chips[i];
              return ActionChip(
                avatar: Icon(c.icon, size: 16, color: c.tint),
                label: Text(
                  c.label,
                  style: GoogleFonts.poppins(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: isDark ? Colors.white : AppTheme.primaryBlack,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
                backgroundColor: isDark
                    ? AppTheme.darkCard
                    : c.tint.withValues(alpha: 0.08),
                side: BorderSide(color: c.tint.withValues(alpha: 0.28)),
                onPressed: () => onSelect(
                  address: c.address,
                  latitude: c.lat,
                  longitude: c.lng,
                  asPickup: false,
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  static IconData _iconForPlaceType(PlaceType type) {
    switch (type) {
      case PlaceType.home:
        return Icons.home_rounded;
      case PlaceType.work:
        return Icons.work_rounded;
      case PlaceType.school:
        return Icons.school_rounded;
      case PlaceType.other:
        return Icons.place_rounded;
    }
  }

  static String _shortLabel(String address) {
    final parts =
        address.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty);
    final list = parts.toList();
    if (list.isEmpty) return address;
    return list.first.length > 22
        ? '${list.first.substring(0, 20)}…'
        : list.first;
  }
}

class _QuickChipData {
  final String label;
  final IconData icon;
  final String address;
  final double lat;
  final double lng;
  final Color tint;

  const _QuickChipData({
    required this.label,
    required this.icon,
    required this.address,
    required this.lat,
    required this.lng,
    required this.tint,
  });
}
