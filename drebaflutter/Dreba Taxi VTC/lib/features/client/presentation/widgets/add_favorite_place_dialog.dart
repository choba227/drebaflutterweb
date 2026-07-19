import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../../core/services/address_search_service.dart';
import '../../../../core/services/location_service.dart';
import '../../../../core/services/saved_places_service.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/haptic_feedback_helper.dart';
import '../../../../core/utils/responsive_helper.dart';

/// Suggestions rapides de noms avec type associé
const List<Map<String, dynamic>> _kQuickNames = [
  {'label': 'Maison', 'type': PlaceType.home},
  {'label': 'Travail', 'type': PlaceType.work},
  {'label': 'École', 'type': PlaceType.school},
  {'label': 'Autre', 'type': PlaceType.other},
];

/// Paramètres optionnels pour pré-remplir depuis la carte
class AddFavoritePlaceParams {
  final String address;
  final double latitude;
  final double longitude;

  const AddFavoritePlaceParams({
    required this.address,
    required this.latitude,
    required this.longitude,
  });
}

/// Dialogue pour ajouter un lieu favori avec recherche d'adresse.
/// [initialParams] : optionnel, pré-remplit avec une adresse (ex: depuis la carte).
/// Retourne le SavedPlace créé ou null si annulé.
Future<SavedPlace?> showAddFavoritePlaceDialog(
  BuildContext context, {
  AddFavoritePlaceParams? initialParams,
  PlaceType? initialPlaceType,
}) async {
  return showModalBottomSheet<SavedPlace?>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => _AddFavoritePlaceSheet(
      initialParams: initialParams,
      initialPlaceType: initialPlaceType,
    ),
  );
}

class _AddFavoritePlaceSheet extends StatefulWidget {
  final AddFavoritePlaceParams? initialParams;
  final PlaceType? initialPlaceType;

  const _AddFavoritePlaceSheet({
    this.initialParams,
    this.initialPlaceType,
  });

  @override
  State<_AddFavoritePlaceSheet> createState() => _AddFavoritePlaceSheetState();
}

class _AddFavoritePlaceSheetState extends State<_AddFavoritePlaceSheet> {
  final _searchController = TextEditingController();
  final _nameController = TextEditingController();
  final _scrollController = ScrollController();
  Timer? _debounceTimer;
  List<AddressSuggestion> _suggestions = [];
  bool _showSuggestions = false;
  bool _isSearching = false;
  AddressSuggestion? _selectedSuggestion;
  bool _isSaving = false;
  PlaceType _selectedType = PlaceType.other;

  @override
  void initState() {
    super.initState();
    _searchController.addListener(_onSearchChanged);
    final initialType = widget.initialPlaceType;
    if (initialType != null) {
      _selectedType = initialType;
      final quick = _kQuickNames.firstWhere(
        (e) => e['type'] == initialType,
        orElse: () => {'label': 'Autre', 'type': PlaceType.other},
      );
      _nameController.text = quick['label'] as String;
    }
    final p = widget.initialParams;
    if (p != null) {
      _selectedSuggestion = AddressSuggestion(
        address: p.address,
        latitude: p.latitude,
        longitude: p.longitude,
        street: '',
        locality: '',
        subLocality: '',
      );
      _searchController.text = p.address;
      _nameController.text =
          p.address.length > 30 ? p.address.substring(0, 30) : p.address;
      _showSuggestions = false;
    }
  }

  @override
  void dispose() {
    _debounceTimer?.cancel();
    _searchController.removeListener(_onSearchChanged);
    _searchController.dispose();
    _nameController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _onSearchChanged() {
    _debounceTimer?.cancel();
    final query = _searchController.text.trim();
    if (query.length < 2) {
      setState(() {
        _suggestions = [];
        _showSuggestions = false;
        _selectedSuggestion = null;
      });
      return;
    }
    _debounceTimer = Timer(const Duration(milliseconds: 400), () async {
      setState(() => _isSearching = true);
      try {
        final results = await AddressSearchService.searchAddresses(query);
        if (mounted) {
          setState(() {
            _suggestions = results.take(5).toList();
            _showSuggestions = true;
            _isSearching = false;
          });
        }
      } catch (e) {
        if (mounted) {
          setState(() {
            _suggestions = [];
            _isSearching = false;
          });
        }
      }
    });
  }

  Future<void> _useMyLocation() async {
    setState(() => _isSearching = true);
    try {
      final position = await LocationService.getCurrentPosition();
      if (position == null || !mounted) {
        setState(() => _isSearching = false);
        return;
      }
      final address = await LocationService.getAddressFromCoordinates(
        position.latitude,
        position.longitude,
      );
      if (mounted) {
        setState(() {
          _selectedSuggestion = AddressSuggestion(
            address: address.isNotEmpty ? address : 'Ma position actuelle',
            latitude: position.latitude,
            longitude: position.longitude,
            street: '',
            locality: '',
            subLocality: '',
          );
          _searchController.text = address.isNotEmpty ? address : 'Ma position';
          _nameController.text = 'Ma position';
          _showSuggestions = false;
          _isSearching = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isSearching = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Erreur: ${e.toString()}'),
            backgroundColor: AppTheme.errorRed,
          ),
        );
      }
    }
  }

  void _onQuickNameTap(String label, PlaceType type) {
    _nameController.text = label;
    setState(() => _selectedType = type);
  }

  Future<void> _savePlace() async {
    HapticFeedbackHelper.medium();
    final suggestion = _selectedSuggestion;
    if (suggestion == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Veuillez sélectionner une adresse'),
          backgroundColor: AppTheme.errorRed,
        ),
      );
      return;
    }

    final name = _nameController.text.trim();
    if (name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Donnez un nom à ce lieu (ex: Maison, Travail)'),
          backgroundColor: AppTheme.errorRed,
        ),
      );
      return;
    }

    final exists = await SavedPlacesService.placeExists(
      suggestion.address,
      suggestion.latitude,
      suggestion.longitude,
    );
    if (exists) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Ce lieu est déjà dans vos favoris'),
            backgroundColor: AppTheme.primaryOrange,
          ),
        );
      }
      return;
    }

    setState(() => _isSaving = true);
    try {
      final success = await SavedPlacesService.savePlace(
        name: name,
        address: suggestion.address,
        latitude: suggestion.latitude,
        longitude: suggestion.longitude,
        placeType: _selectedType,
      );
      if (mounted) {
        setState(() => _isSaving = false);
        if (success) {
          final places = await SavedPlacesService.getSavedPlaces();
          final saved = places.isNotEmpty ? places.first : null;
          if (saved != null) Navigator.pop(context, saved);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('$name ajouté à vos favoris'),
              backgroundColor: AppTheme.primaryGreen,
              behavior: SnackBarBehavior.floating,
            ),
          );
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Erreur lors de l\'enregistrement'),
              backgroundColor: AppTheme.errorRed,
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isSaving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Erreur: ${e.toString()}'),
            backgroundColor: AppTheme.errorRed,
          ),
        );
      }
    }
  }

  IconData _iconForType(PlaceType type) {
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

  @override
  Widget build(BuildContext context) {
    final padding = ResponsiveHelper.spacing(context);
    final borderRadius = ResponsiveHelper.borderRadius(context);

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.92,
      ),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        boxShadow: [
          BoxShadow(
            color: Colors.black26,
            blurRadius: 20,
            offset: Offset(0, -4),
          ),
        ],
      ),
      child: SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 12),
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.grey[300],
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            )
                .animate()
                .fadeIn(duration: 200.ms)
                .scale(begin: const Offset(0.8, 0.8), end: const Offset(1, 1)),
            Padding(
              padding: EdgeInsets.all(padding),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [
                              AppTheme.primaryOrange.withOpacity(0.2),
                              AppTheme.accentOrange.withOpacity(0.1),
                            ],
                          ),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(Icons.star_rounded,
                            color: AppTheme.primaryOrange, size: 28),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              widget.initialParams != null
                                  ? 'Enregistrer ce lieu'
                                  : 'Nouveau lieu favori',
                              style: GoogleFonts.poppins(
                                fontSize: 22,
                                fontWeight: FontWeight.w700,
                                color: AppTheme.primaryBlack,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              widget.initialParams != null
                                  ? 'Choisissez un type et un nom'
                                  : 'Recherchez ou utilisez votre position',
                              style: GoogleFonts.poppins(
                                fontSize: 13,
                                color: AppTheme.grey600,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () => Navigator.pop(context),
                        style: IconButton.styleFrom(
                          backgroundColor: AppTheme.grey100,
                          foregroundColor: AppTheme.grey600,
                        ),
                      ),
                    ],
                  ).animate().fadeIn(duration: 250.ms, delay: 50.ms).slideY(
                      begin: 0.1, end: 0, duration: 280.ms, delay: 50.ms),
                  const SizedBox(height: 24),
                  TextField(
                    controller: _searchController,
                    decoration: InputDecoration(
                      hintText: 'Rechercher une adresse...',
                      hintStyle: GoogleFonts.poppins(color: AppTheme.grey500),
                      prefixIcon: _isSearching
                          ? SizedBox(
                              width: 24,
                              height: 24,
                              child: Padding(
                                padding: const EdgeInsets.all(12),
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: AppTheme.primaryOrange,
                                ),
                              ),
                            )
                          : Icon(Icons.search_rounded, color: AppTheme.grey500),
                      suffixIcon: IconButton(
                        icon: Icon(Icons.my_location_rounded,
                            color: AppTheme.primaryOrange),
                        onPressed: _isSearching ? null : _useMyLocation,
                        tooltip: 'Ma position',
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(borderRadius),
                        borderSide: BorderSide(color: AppTheme.grey300),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(borderRadius),
                        borderSide: BorderSide(color: AppTheme.grey300),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(borderRadius),
                        borderSide: const BorderSide(
                            color: AppTheme.primaryOrange, width: 2),
                      ),
                      filled: true,
                      fillColor: AppTheme.grey50,
                    ),
                    style: GoogleFonts.poppins(
                        fontSize: 15, color: AppTheme.primaryBlack),
                  ).animate().fadeIn(duration: 250.ms, delay: 100.ms).slideY(
                      begin: 0.08, end: 0, duration: 280.ms, delay: 100.ms),
                  if (_showSuggestions && _suggestions.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Container(
                      constraints: const BoxConstraints(maxHeight: 240),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(borderRadius),
                        border: Border.all(color: AppTheme.grey200),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withOpacity(0.06),
                            blurRadius: 16,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: ListView.builder(
                        shrinkWrap: true,
                        itemCount: _suggestions.length,
                        itemBuilder: (context, index) {
                          final s = _suggestions[index];
                          return Material(
                            color: Colors.transparent,
                            child: InkWell(
                              onTap: () {
                                setState(() {
                                  _selectedSuggestion = s;
                                  _searchController.text = s.address;
                                  final defaultName = s.locality.isNotEmpty
                                      ? s.locality
                                      : (s.street.isNotEmpty
                                          ? s.street
                                          : 'Lieu');
                                  _nameController.text = defaultName;
                                  _showSuggestions = false;
                                });
                              },
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 16, vertical: 14),
                                child: Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.all(8),
                                      decoration: BoxDecoration(
                                        color: AppTheme.primaryOrange
                                            .withOpacity(0.1),
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: Icon(Icons.location_on_rounded,
                                          color: AppTheme.primaryOrange,
                                          size: 22),
                                    ),
                                    const SizedBox(width: 14),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            s.address,
                                            style: GoogleFonts.poppins(
                                              fontSize: 14,
                                              fontWeight: FontWeight.w500,
                                              color: AppTheme.primaryBlack,
                                            ),
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                          if (s.locality.isNotEmpty)
                                            Text(
                                              s.locality,
                                              style: GoogleFonts.poppins(
                                                  fontSize: 12,
                                                  color: AppTheme.grey600),
                                            ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    )
                        .animate()
                        .fadeIn(duration: 200.ms)
                        .slideY(begin: -0.05, end: 0, duration: 250.ms),
                  ],
                  if (_selectedSuggestion != null) ...[
                    const SizedBox(height: 24),
                    Text(
                      'Nom du lieu',
                      style: GoogleFonts.poppins(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.primaryBlack,
                      ),
                    )
                        .animate()
                        .fadeIn(duration: 200.ms)
                        .slideX(begin: -0.02, end: 0),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: _kQuickNames.map((e) {
                        final label = e['label'] as String;
                        final type = e['type'] as PlaceType;
                        final isSelected = _nameController.text == label;
                        return GestureDetector(
                          onTap: () => _onQuickNameTap(label, type),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 200),
                            padding: const EdgeInsets.symmetric(
                                horizontal: 16, vertical: 12),
                            decoration: BoxDecoration(
                              color: isSelected
                                  ? AppTheme.primaryOrange.withOpacity(0.15)
                                  : AppTheme.grey100,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: isSelected
                                    ? AppTheme.primaryOrange
                                    : Colors.transparent,
                                width: 2,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  _iconForType(type),
                                  size: 20,
                                  color: isSelected
                                      ? AppTheme.primaryOrange
                                      : AppTheme.grey600,
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  label,
                                  style: GoogleFonts.poppins(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w500,
                                    color: isSelected
                                        ? AppTheme.primaryOrange
                                        : AppTheme.primaryBlack,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      }).toList(),
                    ).animate().fadeIn(duration: 250.ms, delay: 50.ms).slideY(
                        begin: 0.05, end: 0, duration: 280.ms, delay: 50.ms),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _nameController,
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        hintText: 'Ou saisir un nom personnalisé',
                        hintStyle: GoogleFonts.poppins(color: AppTheme.grey500),
                        prefixIcon: Icon(Icons.label_outline_rounded,
                            color: AppTheme.grey500),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(borderRadius),
                          borderSide: BorderSide(color: AppTheme.grey300),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(borderRadius),
                          borderSide: BorderSide(color: AppTheme.grey300),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(borderRadius),
                          borderSide: const BorderSide(
                              color: AppTheme.primaryOrange, width: 2),
                        ),
                        filled: true,
                        fillColor: Colors.white,
                      ),
                      style: GoogleFonts.poppins(
                          fontSize: 15, color: AppTheme.primaryBlack),
                    ).animate().fadeIn(duration: 250.ms, delay: 100.ms).slideY(
                        begin: 0.05, end: 0, duration: 280.ms, delay: 100.ms),
                    const SizedBox(height: 28),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: _isSaving ? null : _savePlace,
                        icon: _isSaving
                            ? SizedBox(
                                width: 22,
                                height: 22,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(Icons.star_rounded, size: 22),
                        label: Text(
                          _isSaving
                              ? 'Enregistrement...'
                              : 'Enregistrer dans mes favoris',
                          style: GoogleFonts.poppins(
                              fontWeight: FontWeight.w600, fontSize: 16),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppTheme.primaryOrange,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(borderRadius),
                          ),
                          elevation: 0,
                        ),
                      ),
                    ).animate().fadeIn(duration: 250.ms, delay: 150.ms).slideY(
                        begin: 0.08, end: 0, duration: 300.ms, delay: 150.ms),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
