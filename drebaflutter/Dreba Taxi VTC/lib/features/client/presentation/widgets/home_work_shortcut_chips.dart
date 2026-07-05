import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../core/services/saved_places_service.dart';
import '../../../../core/theme/app_theme.dart';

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
    return Row(
      children: [
        Expanded(
          child: _buildChip(
            label: 'Maison',
            icon: Icons.home_outlined,
            place: _home,
            type: PlaceType.home,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _buildChip(
            label: 'Travail',
            icon: Icons.work_outline,
            place: _work,
            type: PlaceType.work,
          ),
        ),
      ],
    );
  }

  Widget _buildChip({
    required String label,
    required IconData icon,
    required SavedPlace? place,
    required PlaceType type,
  }) {
    final hasPlace = place != null;
    return Material(
      color: AppTheme.primaryOrange.withOpacity(0.08),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () {
          if (hasPlace) {
            widget.onPlaceSelected(place!);
          } else {
            widget.onAddPlace(type);
          }
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 18, color: AppTheme.primaryOrange),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  hasPlace ? label : '+ $label',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.poppins(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
