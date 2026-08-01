import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../core/services/saved_places_service.dart';

/// Raccourcis Maison / Travail sur l'écran de réservation (type Uber).
class HomeWorkShortcutChips extends StatefulWidget {
  const HomeWorkShortcutChips({
    super.key,
    required this.onPlaceSelected,
    required this.onAddPlace,
  });

  final void Function(SavedPlace place) onPlaceSelected;
  final void Function(PlaceType type) onAddPlace;

  @override
  State<HomeWorkShortcutChips> createState() => _HomeWorkShortcutChipsState();
}

class _HomeWorkShortcutChipsState extends State<HomeWorkShortcutChips> {
  SavedPlace? _home;
  SavedPlace? _work;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final home = await SavedPlacesService.getPlaceByType(PlaceType.home);
    final work = await SavedPlacesService.getPlaceByType(PlaceType.work);
    if (!mounted) return;
    setState(() {
      _home = home;
      _work = work;
    });
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      physics: const BouncingScrollPhysics(),
      child: Row(
        children: [
          _buildChip(
            label: 'Maison',
            icon: Icons.home_rounded,
            place: _home,
            type: PlaceType.home,
          ),
          const SizedBox(width: 6),
          _buildChip(
            label: 'Travail',
            icon: Icons.work_rounded,
            place: _work,
            type: PlaceType.work,
          ),
        ],
      ),
    );
  }

  Widget _buildChip({
    required String label,
    required IconData icon,
    required SavedPlace? place,
    required PlaceType type,
  }) {
    final hasPlace = place != null;
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final bg = isDark ? const Color(0xFF252525) : const Color(0xFFF3F3F3);
    final fg = theme.colorScheme.onSurface;
    final muted = isDark ? const Color(0xFFB0B0B0) : const Color(0xFF616161);
    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(28),
      child: InkWell(
        borderRadius: BorderRadius.circular(28),
        onTap: () {
          if (hasPlace) {
            widget.onPlaceSelected(place);
          } else {
            widget.onAddPlace(type);
          }
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 16, color: hasPlace ? fg : muted),
              const SizedBox(width: 8),
              Text(
                hasPlace ? label : '+ $label',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.poppins(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: hasPlace ? fg : muted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
