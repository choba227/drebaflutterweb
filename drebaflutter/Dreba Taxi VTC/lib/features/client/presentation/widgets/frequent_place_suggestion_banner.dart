import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../core/services/frequent_places_service.dart';
import '../../../../core/services/saved_places_service.dart';
import '../../../../core/theme/app_theme.dart';
import 'add_favorite_place_dialog.dart';

/// Bannière style Uber : propose d'enregistrer un lieu fréquent en favori.
class FrequentPlaceSuggestionBanner extends StatefulWidget {
  final VoidCallback? onSaved;
  final VoidCallback? onDismissed;

  const FrequentPlaceSuggestionBanner({
    super.key,
    this.onSaved,
    this.onDismissed,
  });

  @override
  State<FrequentPlaceSuggestionBanner> createState() =>
      _FrequentPlaceSuggestionBannerState();
}

class _FrequentPlaceSuggestionBannerState
    extends State<FrequentPlaceSuggestionBanner> {
  FrequentPlace? _suggestion;
  bool _loading = true;
  bool _hidden = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final s = await FrequentPlacesService.getSuggestion();
    if (mounted) {
      setState(() {
        _suggestion = s;
        _loading = false;
      });
    }
  }

  Future<void> _dismiss() async {
    final s = _suggestion;
    if (s == null) return;
    HapticFeedback.selectionClick();
    await FrequentPlacesService.dismissSuggestion(s.key);
    if (mounted) {
      setState(() => _hidden = true);
      widget.onDismissed?.call();
    }
  }

  Future<void> _openSaveFlow() async {
    final s = _suggestion;
    if (s == null || !mounted) return;
    HapticFeedback.lightImpact();

    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => _QuickSaveFavoriteSheet(suggestion: s),
    );

    if (saved == true && mounted) {
      setState(() => _hidden = true);
      widget.onSaved?.call();
    }
  }

  String _shortAddress(String address) {
    final parts = address.split(',');
    if (parts.isEmpty) return address;
    final first = parts.first.trim();
    if (parts.length == 1) return first;
    final second = parts[1].trim();
    // Ville / code postal souvent en 2e segment
    if (second.length <= 28) return '$first, $second';
    return first;
  }

  @override
  Widget build(BuildContext context) {
    if (_loading || _hidden || _suggestion == null) {
      return const SizedBox.shrink();
    }

    final s = _suggestion!;
    final short = _shortAddress(s.address);

    return Material(
      color: Colors.transparent,
      child: Container(
        margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.12),
              blurRadius: 24,
              offset: const Offset(0, 8),
              spreadRadius: -2,
            ),
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.04),
              blurRadius: 4,
              offset: const Offset(0, 1),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: InkWell(
            onTap: _openSaveFlow,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 14, 8, 14),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: const BoxDecoration(
                      color: AppTheme.primaryBlack,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.favorite_border_rounded,
                      color: Colors.white,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Enregistrer ce lieu ?',
                          style: GoogleFonts.poppins(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.primaryBlack,
                            height: 1.25,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          short,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.poppins(
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                            color: AppTheme.grey700,
                            height: 1.3,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Visité ${s.visitCount} fois',
                          style: GoogleFonts.poppins(
                            fontSize: 12,
                            fontWeight: FontWeight.w400,
                            color: AppTheme.grey500,
                          ),
                        ),
                        const SizedBox(height: 12),
                        SizedBox(
                          height: 40,
                          child: ElevatedButton(
                            onPressed: _openSaveFlow,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppTheme.primaryBlack,
                              foregroundColor: Colors.white,
                              elevation: 0,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 18,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(24),
                              ),
                            ),
                            child: Text(
                              'Enregistrer',
                              style: GoogleFonts.poppins(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: _dismiss,
                    tooltip: 'Masquer',
                    visualDensity: VisualDensity.compact,
                    style: IconButton.styleFrom(
                      foregroundColor: AppTheme.grey500,
                      padding: const EdgeInsets.all(6),
                      minimumSize: const Size(36, 36),
                    ),
                    icon: const Icon(Icons.close_rounded, size: 20),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    )
        .animate()
        .fadeIn(duration: 280.ms)
        .slideY(begin: -0.08, end: 0, duration: 320.ms, curve: Curves.easeOutCubic);
  }
}

/// Feuille Uber : choix rapide Maison / Travail / Autre puis enregistrement.
class _QuickSaveFavoriteSheet extends StatefulWidget {
  final FrequentPlace suggestion;

  const _QuickSaveFavoriteSheet({required this.suggestion});

  @override
  State<_QuickSaveFavoriteSheet> createState() =>
      _QuickSaveFavoriteSheetState();
}

class _QuickSaveFavoriteSheetState extends State<_QuickSaveFavoriteSheet> {
  PlaceType? _selected;
  final _nameController = TextEditingController();
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  String get _defaultOtherName {
    final parts = widget.suggestion.address.split(',');
    final first = parts.isNotEmpty ? parts.first.trim() : 'Mon lieu';
    return first.length > 40 ? '${first.substring(0, 40)}…' : first;
  }

  Future<void> _save(PlaceType type, {String? customName}) async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });

    final name = switch (type) {
      PlaceType.home => 'Maison',
      PlaceType.work => 'Travail',
      PlaceType.school => 'École',
      PlaceType.other => (customName?.trim().isNotEmpty == true)
          ? customName!.trim()
          : _defaultOtherName,
    };

    try {
      // Pour "Autre", éviter les doublons exacts. Maison/Travail remplacent.
      if (type == PlaceType.other) {
        final exists = await SavedPlacesService.placeExists(
          widget.suggestion.address,
          widget.suggestion.latitude,
          widget.suggestion.longitude,
        );
        if (exists) {
          if (!mounted) return;
          setState(() {
            _saving = false;
            _error = 'Ce lieu est déjà dans vos favoris';
          });
          return;
        }
      }

      final ok = await SavedPlacesService.savePlace(
        name: name,
        address: widget.suggestion.address,
        latitude: widget.suggestion.latitude,
        longitude: widget.suggestion.longitude,
        placeType: type,
      );

      if (!mounted) return;

      if (ok) {
        await FrequentPlacesService.markSavedAsFavorite(widget.suggestion.key);
        HapticFeedback.mediumImpact();
        final messenger = ScaffoldMessenger.maybeOf(context);
        final message = type == PlaceType.home
            ? 'Maison enregistrée'
            : type == PlaceType.work
                ? 'Travail enregistré'
                : '$name ajouté aux favoris';
        Navigator.pop(context, true);
        messenger?.showSnackBar(
          SnackBar(
            content: Text(
              message,
              style: GoogleFonts.poppins(fontWeight: FontWeight.w500),
            ),
            backgroundColor: AppTheme.primaryBlack,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            duration: const Duration(seconds: 2),
          ),
        );
      } else {
        setState(() {
          _saving = false;
          _error = 'Impossible d\'enregistrer ce lieu';
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = 'Erreur : ${e.toString()}';
      });
    }
  }

  Future<void> _onTypeTap(PlaceType type) async {
    HapticFeedback.selectionClick();
    if (type == PlaceType.other) {
      setState(() {
        _selected = PlaceType.other;
        if (_nameController.text.isEmpty) {
          _nameController.text = _defaultOtherName;
        }
      });
      return;
    }
    setState(() => _selected = type);
    await _save(type);
  }

  Future<void> _openFullEditor() async {
    final result = await showAddFavoritePlaceDialog(
      context,
      initialParams: AddFavoritePlaceParams(
        address: widget.suggestion.address,
        latitude: widget.suggestion.latitude,
        longitude: widget.suggestion.longitude,
      ),
    );
    if (!mounted) return;
    if (result != null) {
      await FrequentPlacesService.markSavedAsFavorite(widget.suggestion.key);
      Navigator.pop(context, true);
    }
  }

  Widget _typeTile({
    required PlaceType type,
    required IconData icon,
    required String label,
    required String subtitle,
  }) {
    final selected = _selected == type;
    final busy = _saving && selected && type != PlaceType.other;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: _saving ? null : () => _onTypeTap(type),
        borderRadius: BorderRadius.circular(14),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          decoration: BoxDecoration(
            color: selected
                ? AppTheme.primaryBlack.withValues(alpha: 0.06)
                : AppTheme.grey50,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selected ? AppTheme.primaryBlack : AppTheme.grey200,
              width: selected ? 1.5 : 1,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: selected ? AppTheme.primaryBlack : Colors.white,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: selected ? AppTheme.primaryBlack : AppTheme.grey200,
                  ),
                ),
                child: busy
                    ? const Padding(
                        padding: EdgeInsets.all(12),
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : Icon(
                        icon,
                        size: 22,
                        color: selected
                            ? Colors.white
                            : AppTheme.primaryBlack,
                      ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: GoogleFonts.poppins(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.primaryBlack,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: GoogleFonts.poppins(
                        fontSize: 12,
                        color: AppTheme.grey600,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.chevron_right_rounded,
                color: AppTheme.grey400,
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.of(context).viewInsets.bottom;
    final address = widget.suggestion.address;

    return Padding(
      padding: EdgeInsets.only(bottom: bottom),
      child: Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 16),
                    decoration: BoxDecoration(
                      color: AppTheme.grey300,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        'Enregistrer ce lieu',
                        style: GoogleFonts.poppins(
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.primaryBlack,
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.pop(context, false),
                      style: IconButton.styleFrom(
                        backgroundColor: AppTheme.grey100,
                        foregroundColor: AppTheme.grey700,
                      ),
                      icon: const Icon(Icons.close_rounded, size: 20),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppTheme.grey50,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppTheme.grey200),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.place_rounded,
                        color: AppTheme.primaryBlack,
                        size: 22,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              address,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: GoogleFonts.poppins(
                                fontSize: 13,
                                fontWeight: FontWeight.w500,
                                color: AppTheme.primaryBlack,
                                height: 1.35,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Visité ${widget.suggestion.visitCount} fois',
                              style: GoogleFonts.poppins(
                                fontSize: 12,
                                color: AppTheme.grey500,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                Text(
                  'Choisir un type',
                  style: GoogleFonts.poppins(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.grey600,
                    letterSpacing: 0.2,
                  ),
                ),
                const SizedBox(height: 10),
                _typeTile(
                  type: PlaceType.home,
                  icon: Icons.home_rounded,
                  label: 'Maison',
                  subtitle: 'Remplace votre adresse domicile',
                ),
                const SizedBox(height: 8),
                _typeTile(
                  type: PlaceType.work,
                  icon: Icons.work_outline_rounded,
                  label: 'Travail',
                  subtitle: 'Remplace votre adresse professionnelle',
                ),
                const SizedBox(height: 8),
                _typeTile(
                  type: PlaceType.other,
                  icon: Icons.bookmark_border_rounded,
                  label: 'Autre',
                  subtitle: 'Donner un nom personnalisé',
                ),
                if (_selected == PlaceType.other) ...[
                  const SizedBox(height: 16),
                  Text(
                    'Nom du lieu',
                    style: GoogleFonts.poppins(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.grey600,
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _nameController,
                    autofocus: true,
                    textCapitalization: TextCapitalization.sentences,
                    style: GoogleFonts.poppins(
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                    ),
                    decoration: InputDecoration(
                      hintText: 'Ex. Salle de sport, Chez maman…',
                      hintStyle: GoogleFonts.poppins(color: AppTheme.grey400),
                      filled: true,
                      fillColor: AppTheme.grey50,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 14,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide(color: AppTheme.grey200),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide(color: AppTheme.grey200),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: const BorderSide(
                          color: AppTheme.primaryBlack,
                          width: 1.5,
                        ),
                      ),
                    ),
                    onSubmitted: (_) {
                      if (!_saving) {
                        _save(PlaceType.other,
                            customName: _nameController.text);
                      }
                    },
                  ),
                  const SizedBox(height: 14),
                  SizedBox(
                    height: 52,
                    child: ElevatedButton(
                      onPressed: _saving
                          ? null
                          : () => _save(
                                PlaceType.other,
                                customName: _nameController.text,
                              ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.primaryBlack,
                        foregroundColor: Colors.white,
                        disabledBackgroundColor: AppTheme.grey300,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(28),
                        ),
                      ),
                      child: _saving
                          ? const SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.2,
                                color: Colors.white,
                              ),
                            )
                          : Text(
                              'Enregistrer',
                              style: GoogleFonts.poppins(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                    ),
                  ),
                ],
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    _error!,
                    style: GoogleFonts.poppins(
                      fontSize: 13,
                      color: AppTheme.errorRed,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                TextButton(
                  onPressed: _saving ? null : _openFullEditor,
                  child: Text(
                    'Personnaliser davantage',
                    style: GoogleFonts.poppins(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: AppTheme.grey600,
                      decoration: TextDecoration.underline,
                      decorationColor: AppTheme.grey400,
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
