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
    final chipColor = type == PlaceType.home
        ? const Color(0xFF10B981)
        : const Color(0xFF3B82F6);
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () {
          if (hasPlace) {
            widget.onPlaceSelected(place);
          } else {
            widget.onAddPlace(type);
          }
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 1, vertical: 1),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 9),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: chipColor),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 15, color: chipColor),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    hasPlace ? label : '+ $label',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.poppins(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: chipColor,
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
