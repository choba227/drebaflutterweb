import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../core/services/frequent_places_service.dart';
import '../../../../core/services/saved_places_service.dart';
import '../../../../core/theme/app_theme.dart';
import '../widgets/add_favorite_place_dialog.dart';

/// Bannière : propose d'enregistrer un lieu fréquent en favori.
class FrequentPlaceSuggestionBanner extends StatefulWidget {
  const FrequentPlaceSuggestionBanner({super.key});

  @override
  State<FrequentPlaceSuggestionBanner> createState() =>
      _FrequentPlaceSuggestionBannerState();
}

class _FrequentPlaceSuggestionBannerState
    extends State<FrequentPlaceSuggestionBanner> {
  FrequentPlace? _suggestion;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    final suggestion = await FrequentPlacesService.getSuggestion();
    if (!mounted) return;
    setState(() {
      _suggestion = suggestion;
      _loading = false;
    });
  }

  Future<void> _saveFavorite() async {
    final s = _suggestion;
    if (s == null) return;
    final ok = await SavedPlacesService.savePlace(
      name: _shortLabel(s.address),
      address: s.address,
      latitude: s.latitude,
      longitude: s.longitude,
    );
    if (!mounted) return;
    if (ok) {
      await FrequentPlacesService.markSavedAsFavorite(s.key);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${_shortLabel(s.address)} ajouté à vos favoris'),
          backgroundColor: AppTheme.primaryGreen,
        ),
      );
      setState(() => _suggestion = null);
    }
  }

  Future<void> _openCustomize() async {
    final s = _suggestion;
    if (s == null) return;
    final saved = await showAddFavoritePlaceDialog(
      context,
      initialParams: AddFavoritePlaceParams(
        address: s.address,
        latitude: s.latitude,
        longitude: s.longitude,
      ),
    );
    if (!mounted) return;
    if (saved != null) {
      await FrequentPlacesService.markSavedAsFavorite(s.key);
      setState(() => _suggestion = null);
    }
  }

  String _shortLabel(String address) {
    final parts = address.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty);
    final list = parts.toList();
    if (list.isEmpty) return 'Mon lieu';
    return list.first.length > 28 ? '${list.first.substring(0, 28)}…' : list.first;
  }

  @override
  Widget build(BuildContext context) {
    if (_loading || _suggestion == null) return const SizedBox.shrink();

    final s = _suggestion!;
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final bg = isDark
        ? AppTheme.primaryGreen.withOpacity(0.15)
        : AppTheme.primaryGreen.withOpacity(0.08);
    final border = isDark ? AppTheme.darkBorder : AppTheme.grey300;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Material(
        color: bg,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          onTap: _openCustomize,
          borderRadius: BorderRadius.circular(14),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: border),
            ),
            child: Row(
              children: [
                const Icon(Icons.auto_awesome, color: AppTheme.primaryGreen, size: 22),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Lieu fréquent',
                        style: GoogleFonts.poppins(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.primaryGreen,
                        ),
                      ),
                      Text(
                        'Enregistrer « ${_shortLabel(s.address)} » en favori ?',
                        style: GoogleFonts.poppins(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          color: theme.colorScheme.onSurface,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        'Visité ${s.visitCount} fois',
                        style: GoogleFonts.poppins(
                          fontSize: 11,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Plus tard',
                  icon: const Icon(Icons.close, size: 20),
                  onPressed: () async {
                    await FrequentPlacesService.dismissSuggestion(s.key);
                    if (mounted) setState(() => _suggestion = null);
                  },
                ),
                TextButton(
                  onPressed: _saveFavorite,
                  child: Text(
                    'Ajouter',
                    style: GoogleFonts.poppins(
                      fontWeight: FontWeight.w700,
                      color: AppTheme.primaryGreen,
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
