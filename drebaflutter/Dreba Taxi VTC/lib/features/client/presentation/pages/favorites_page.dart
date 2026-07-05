import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../../core/services/saved_places_service.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/haptic_feedback_helper.dart';
import '../../../../core/utils/responsive_helper.dart';
import '../../../../core/widgets/skeleton_loading.dart';
import '../widgets/add_favorite_place_dialog.dart';

/// Mode de tri des lieux favoris
enum _SortMode { recent, name, type }

/// Page dédiée aux lieux favoris avec logique complète de création et gestion.
class FavoritesPage extends StatefulWidget {
  final bool embeddedInTab;

  const FavoritesPage({super.key, this.embeddedInTab = false});

  @override
  State<FavoritesPage> createState() => _FavoritesPageState();
}

class _FavoritesPageState extends State<FavoritesPage>
    with AutomaticKeepAliveClientMixin {
  List<SavedPlace> _places = [];
  bool _isLoading = true;
  String _filterType = 'all';
  _SortMode _sortMode = _SortMode.recent;
  final _searchController = TextEditingController();
  String _searchQuery = '';

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _loadPlaces();
    _searchController.addListener(() {
      setState(
          () => _searchQuery = _searchController.text.trim().toLowerCase());
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadPlaces() async {
    if (!mounted) return;
    setState(() => _isLoading = true);
    final places = await SavedPlacesService.getSavedPlaces();
    if (mounted) {
      setState(() {
        _places = places;
        _isLoading = false;
      });
    }
  }

  List<SavedPlace> get _filteredPlaces {
    var list = _places;
    if (_filterType != 'all') {
      list = list.where((p) => p.placeType.name == _filterType).toList();
    }
    if (_searchQuery.isNotEmpty) {
      list = list.where((p) {
        return p.name.toLowerCase().contains(_searchQuery) ||
            p.address.toLowerCase().contains(_searchQuery);
      }).toList();
    }
    switch (_sortMode) {
      case _SortMode.name:
        list = List.from(list)..sort((a, b) => a.name.compareTo(b.name));
        break;
      case _SortMode.type:
        list = List.from(list)
          ..sort((a, b) => a.placeType.name.compareTo(b.placeType.name));
        break;
      case _SortMode.recent:
        list = List.from(list)
          ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    }
    return list;
  }

  static IconData _iconForType(PlaceType type) {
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

  static String _labelForType(PlaceType type) {
    switch (type) {
      case PlaceType.home:
        return 'Maison';
      case PlaceType.work:
        return 'Travail';
      case PlaceType.school:
        return 'École';
      case PlaceType.other:
        return 'Autre';
    }
  }

  static Color _colorForType(PlaceType type) {
    switch (type) {
      case PlaceType.home:
        return const Color(0xFF10B981);
      case PlaceType.work:
        return const Color(0xFF3B82F6);
      case PlaceType.school:
        return const Color(0xFF8B5CF6);
      case PlaceType.other:
        return AppTheme.primaryOrange;
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final padding = ResponsiveHelper.spacing(context);
    final borderRadius = ResponsiveHelper.borderRadius(context);
    final scaffoldBg = theme.scaffoldBackgroundColor;
    final appBarBg = theme.colorScheme.surface;
    final titleColor = theme.colorScheme.onSurface;
    final subtitleColor = isDark ? AppTheme.darkTextSecondary : AppTheme.grey600;

    return Scaffold(
      backgroundColor: scaffoldBg,
      body: RefreshIndicator(
        onRefresh: _loadPlaces,
        color: AppTheme.primaryOrange,
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            if (!widget.embeddedInTab)
              SliverAppBar(
                expandedHeight: 120,
                pinned: true,
                backgroundColor: appBarBg,
                elevation: 0,
                leading: IconButton(
                  icon: Icon(Icons.arrow_back_rounded, color: titleColor),
                  onPressed: () {
                    HapticFeedbackHelper.light();
                    context.pop();
                  },
                ),
                flexibleSpace: FlexibleSpaceBar(
                  titlePadding: const EdgeInsets.only(left: 56, bottom: 16),
                  title: Text(
                    'Mes lieux favoris',
                    style: GoogleFonts.poppins(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      color: titleColor,
                    ),
                  ),
                ),
              ),
            if (_isLoading)
              const SliverFillRemaining(
                child: Center(
                  child: SkeletonPageLoading(message: 'Chargement des favoris...'),
                ),
              )
            else ...[
              SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(
                      padding, padding, padding, padding * 0.5),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              _places.isEmpty
                                  ? 'Enregistrez vos adresses fréquentes pour réserver en un clic'
                                  : '${_places.length} lieu${_places.length > 1 ? 'x' : ''} enregistré${_places.length > 1 ? 's' : ''}',
                              style: GoogleFonts.poppins(
                                fontSize: 14,
                                color: subtitleColor,
                              ),
                            ),
                          ),
                          if (_places.isNotEmpty)
                            PopupMenuButton<_SortMode>(
                              icon: Icon(Icons.sort_rounded,
                                  color: AppTheme.primaryOrange, size: 24),
                              tooltip: 'Trier',
                              onSelected: (mode) =>
                                  setState(() => _sortMode = mode),
                              itemBuilder: (ctx) => [
                                PopupMenuItem(
                                  value: _SortMode.recent,
                                  child: Row(
                                    children: [
                                      Icon(
                                          _sortMode == _SortMode.recent
                                              ? Icons.check
                                              : Icons.circle_outlined,
                                          size: 20,
                                          color: AppTheme.primaryOrange),
                                      const SizedBox(width: 12),
                                      Text('Plus récents',
                                          style: GoogleFonts.poppins()),
                                    ],
                                  ),
                                ),
                                PopupMenuItem(
                                  value: _SortMode.name,
                                  child: Row(
                                    children: [
                                      Icon(
                                          _sortMode == _SortMode.name
                                              ? Icons.check
                                              : Icons.circle_outlined,
                                          size: 20,
                                          color: AppTheme.primaryOrange),
                                      const SizedBox(width: 12),
                                      Text('Par nom',
                                          style: GoogleFonts.poppins()),
                                    ],
                                  ),
                                ),
                                PopupMenuItem(
                                  value: _SortMode.type,
                                  child: Row(
                                    children: [
                                      Icon(
                                          _sortMode == _SortMode.type
                                              ? Icons.check
                                              : Icons.circle_outlined,
                                          size: 20,
                                          color: AppTheme.primaryOrange),
                                      const SizedBox(width: 12),
                                      Text('Par type',
                                          style: GoogleFonts.poppins()),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                        ],
                      ),
                      if (_places.length >= 5) ...[
                        const SizedBox(height: 12),
                        TextField(
                          controller: _searchController,
                          decoration: InputDecoration(
                            hintText: 'Rechercher un lieu...',
                            hintStyle: GoogleFonts.poppins(
                                color: AppTheme.grey500, fontSize: 14),
                            prefixIcon: Icon(Icons.search_rounded,
                                color: AppTheme.grey500, size: 22),
                            suffixIcon: _searchQuery.isNotEmpty
                                ? IconButton(
                                    icon: const Icon(Icons.clear_rounded,
                                        size: 20),
                                    onPressed: () => _searchController.clear(),
                                  )
                                : null,
                            filled: true,
                            fillColor: isDark ? AppTheme.darkCard : Colors.white,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: BorderSide(
                                  color: isDark ? AppTheme.darkBorder : AppTheme.grey200),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: BorderSide(
                                  color: isDark ? AppTheme.darkBorder : AppTheme.grey200),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: BorderSide(
                                  color: theme.colorScheme.primary, width: 2),
                            ),
                            contentPadding: const EdgeInsets.symmetric(
                                horizontal: 16, vertical: 12),
                          ),
                          style: GoogleFonts.poppins(
                              fontSize: 15, color: titleColor),
                        ),
                      ],
                      if (_places.isNotEmpty) ...[
                        const SizedBox(height: 16),
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [
                              _buildFilterChip('all', 'Tous'),
                              const SizedBox(width: 8),
                              ...PlaceType.values.map((t) => Padding(
                                    padding: const EdgeInsets.only(right: 8),
                                    child: _buildFilterChip(
                                        t.name, _labelForType(t)),
                                  )),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              if (_places.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: _buildEmptyState(padding),
                )
              else
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(padding, 0, padding, 100),
                  sliver: SliverList(
                    delegate: SliverChildBuilderDelegate(
                      (context, index) {
                        final place = _filteredPlaces[index];
                        return _buildPlaceCard(
                            place, index, padding, borderRadius);
                      },
                      childCount: _filteredPlaces.length,
                    ),
                  ),
                ),
            ],
          ],
        ),
      ),
      floatingActionButton: _places.isEmpty ? null : _buildAddButton(padding),
    );
  }

  Widget _buildFilterChip(String value, String label) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final isSelected = _filterType == value;
    final chipBg = isSelected
        ? theme.colorScheme.primary.withOpacity(isDark ? 0.25 : 0.15)
        : (isDark ? AppTheme.darkCard : Colors.white);
    final borderColor = isSelected
        ? theme.colorScheme.primary
        : (isDark ? AppTheme.darkBorder : AppTheme.grey200);
    final textColor = isSelected
        ? theme.colorScheme.primary
        : (isDark ? AppTheme.darkTextSecondary : AppTheme.grey600);

    return GestureDetector(
      onTap: () => setState(() => _filterType = value),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        decoration: BoxDecoration(
          color: chipBg,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: borderColor,
            width: isSelected ? 2 : 1,
          ),
          boxShadow: isSelected && !isDark
              ? [
                  BoxShadow(
                    color: theme.colorScheme.primary.withOpacity(0.15),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ]
              : null,
        ),
        child: Text(
          label,
          style: GoogleFonts.poppins(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: textColor,
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyState(double padding) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final titleColor = theme.colorScheme.onSurface;
    final subtitleColor = isDark ? AppTheme.darkTextSecondary : AppTheme.grey600;
    final accent = theme.colorScheme.primary;

    return Padding(
      padding: EdgeInsets.all(padding * 2),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 140,
            height: 140,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  accent.withOpacity(isDark ? 0.2 : 0.12),
                  accent.withOpacity(isDark ? 0.12 : 0.08),
                ],
              ),
              shape: BoxShape.circle,
              boxShadow: isDark ? null : [
                BoxShadow(
                  color: accent.withOpacity(0.15),
                  blurRadius: 24,
                  spreadRadius: 2,
                ),
              ],
            ),
            child: Icon(
              Icons.star_border_rounded,
              size: 64,
              color: accent.withOpacity(0.8),
            ),
          )
              .animate()
              .scale(duration: 450.ms, curve: Curves.easeOutBack)
              .fadeIn(duration: 350.ms),
          const SizedBox(height: 32),
          Text(
            'Aucun lieu favori',
            style: GoogleFonts.poppins(
              fontSize: 22,
              fontWeight: FontWeight.w700,
              color: titleColor,
            ),
            textAlign: TextAlign.center,
          )
              .animate()
              .fadeIn(duration: 350.ms, delay: 100.ms)
              .slideY(begin: 0.08, end: 0, duration: 350.ms, delay: 100.ms),
          const SizedBox(height: 12),
          Text(
            'Enregistrez votre maison, travail, école ou adresses fréquentes pour réserver une course en un seul clic.',
            style: GoogleFonts.poppins(
              fontSize: 15,
              color: subtitleColor,
              height: 1.5,
            ),
            textAlign: TextAlign.center,
          )
              .animate()
              .fadeIn(duration: 350.ms, delay: 180.ms)
              .slideY(begin: 0.08, end: 0, duration: 350.ms, delay: 180.ms),
          const SizedBox(height: 40),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _openAddDialog(initialPlaceType: PlaceType.home),
                  icon: const Icon(Icons.home_rounded),
                  label: Text(
                    'Maison',
                    style: GoogleFonts.poppins(fontWeight: FontWeight.w600),
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFF10B981),
                    side: const BorderSide(color: Color(0xFF10B981)),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _openAddDialog(initialPlaceType: PlaceType.work),
                  icon: const Icon(Icons.work_rounded),
                  label: Text(
                    'Travail',
                    style: GoogleFonts.poppins(fontWeight: FontWeight.w600),
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFF3B82F6),
                    side: const BorderSide(color: Color(0xFF3B82F6)),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                ),
              ),
            ],
          )
              .animate()
              .fadeIn(duration: 350.ms, delay: 240.ms)
              .slideY(begin: 0.1, end: 0, duration: 380.ms, delay: 240.ms),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: _openAddDialog,
              icon: const Icon(Icons.add_rounded, size: 24),
              label: Text(
                'Ajouter mon premier lieu',
                style: GoogleFonts.poppins(
                    fontSize: 16, fontWeight: FontWeight.w600),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: theme.colorScheme.primary,
                foregroundColor: theme.colorScheme.onPrimary,
                padding: const EdgeInsets.symmetric(vertical: 18),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
                elevation: 0,
                shadowColor: theme.colorScheme.primary.withOpacity(0.4),
              ),
            ),
          )
              .animate()
              .fadeIn(duration: 350.ms, delay: 260.ms)
              .slideY(begin: 0.1, end: 0, duration: 380.ms, delay: 260.ms),
        ],
      ),
    );
  }

  Widget _buildPlaceCard(
      SavedPlace place, int index, double padding, double borderRadius) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cardColor = isDark ? AppTheme.darkCard : Colors.white;
    final titleColor = theme.colorScheme.onSurface;
    final subtitleColor = isDark ? AppTheme.darkTextSecondary : AppTheme.grey600;
    final chevronColor = isDark ? AppTheme.darkTextTertiary : AppTheme.grey400;
    final typeColor = _colorForType(place.placeType);

    return Dismissible(
      key: Key(place.id),
      direction: DismissDirection.endToStart,
      background: Container(
        margin: EdgeInsets.only(bottom: padding),
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 24),
        decoration: BoxDecoration(
          color: AppTheme.errorRed.withOpacity(0.9),
          borderRadius: BorderRadius.circular(borderRadius * 1.2),
        ),
        child: Icon(Icons.delete_rounded, color: theme.colorScheme.onError, size: 28),
      ),
      confirmDismiss: (direction) async {
        return await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text('Supprimer ?',
                style: GoogleFonts.poppins(fontWeight: FontWeight.w700)),
            content: Text(
              '${place.name} sera retiré de vos favoris.',
              style: GoogleFonts.poppins(),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text('Annuler',
                    style: GoogleFonts.poppins(color: AppTheme.grey600)),
              ),
              ElevatedButton(
                onPressed: () => Navigator.pop(ctx, true),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.errorRed,
                  foregroundColor: theme.colorScheme.onError,
                ),
                child: Text('Supprimer',
                    style: GoogleFonts.poppins(fontWeight: FontWeight.w600)),
              ),
            ],
          ),
        );
      },
      onDismissed: (_) async {
        await SavedPlacesService.deletePlace(place.id);
        if (mounted) {
          setState(() => _places.removeWhere((p) => p.id == place.id));
        }
      },
      child: Container(
        margin: EdgeInsets.only(bottom: padding),
        child: Material(
          color: cardColor,
          borderRadius: BorderRadius.circular(borderRadius * 1.2),
          elevation: isDark ? 0 : 0,
          shadowColor: isDark ? null : Colors.black.withOpacity(0.06),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(borderRadius * 1.2),
            side: isDark ? const BorderSide(color: AppTheme.darkBorder) : BorderSide.none,
          ),
          child: InkWell(
            onTap: () => _showPlaceActions(place),
            borderRadius: BorderRadius.circular(borderRadius * 1.2),
            child: Padding(
              padding: EdgeInsets.all(padding),
              child: Row(
                children: [
                  Container(
                    width: 56,
                    height: 56,
                    decoration: BoxDecoration(
                      color: typeColor.withOpacity(isDark ? 0.25 : 0.12),
                      borderRadius: BorderRadius.circular(borderRadius),
                    ),
                    child: Icon(_iconForType(place.placeType),
                        color: typeColor, size: 28),
                  ),
                  SizedBox(width: padding),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          place.name,
                          style: GoogleFonts.poppins(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: titleColor,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          place.address,
                          style: GoogleFonts.poppins(
                            fontSize: 13,
                            color: subtitleColor,
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: typeColor.withOpacity(isDark ? 0.2 : 0.1),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            _labelForType(place.placeType),
                            style: GoogleFonts.poppins(
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                              color: typeColor,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(Icons.chevron_right_rounded,
                      color: chevronColor, size: 26),
                ],
              ),
            ),
          ),
        ),
      ).animate().fadeIn(duration: 280.ms, delay: (index * 35).ms).slideY(
          begin: 0.06, end: 0, duration: 300.ms, delay: (index * 35).ms),
    );
  }

  Widget _buildAddButton(double padding) {
    final theme = Theme.of(context);
    return Material(
      elevation: 8,
      shadowColor: AppTheme.primaryOrange.withOpacity(0.4),
      borderRadius: BorderRadius.circular(16),
      color: AppTheme.primaryOrange,
      child: InkWell(
        onTap: _openAddDialog,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 18),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.add_rounded, color: theme.colorScheme.onPrimary, size: 26),
              const SizedBox(width: 12),
              Text(
                'Ajouter un lieu',
                style: GoogleFonts.poppins(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: theme.colorScheme.onPrimary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openAddDialog({PlaceType? initialPlaceType}) async {
    final added = await showAddFavoritePlaceDialog(
      context,
      initialPlaceType: initialPlaceType,
    );
    if (added != null && mounted) await _loadPlaces();
  }

  void _showPlaceActions(SavedPlace place) {
    final navigatorContext = context;
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        decoration: BoxDecoration(
          color: Theme.of(ctx).colorScheme.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 20, 24, 32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Theme.of(ctx).colorScheme.outline.withOpacity(0.5),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                Row(
                  children: [
                    Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        color: _colorForType(place.placeType).withOpacity(0.12),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(
                        _iconForType(place.placeType),
                        color: _colorForType(place.placeType),
                        size: 24,
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            place.name,
                            style: GoogleFonts.poppins(
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                              color: Theme.of(ctx).colorScheme.onSurface,
                            ),
                          ),
                          Text(
                            place.address,
                            style: GoogleFonts.poppins(
                                fontSize: 14, color: AppTheme.grey600),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 24),
                _buildActionTile(
                  ctx,
                  icon: Icons.trip_origin_rounded,
                  label: 'Utiliser comme point de départ',
                  onTap: () {
                    Navigator.pop(ctx);
                    navigatorContext.push('/reservation',
                        extra: {'place': place, 'asPickup': true});
                  },
                ),
                _buildActionTile(
                  ctx,
                  icon: Icons.place_rounded,
                  label: 'Utiliser comme destination',
                  onTap: () {
                    Navigator.pop(ctx);
                    navigatorContext.push('/reservation',
                        extra: {'place': place, 'asPickup': false});
                  },
                ),
                _buildActionTile(
                  ctx,
                  icon: Icons.edit_outlined,
                  label: 'Modifier le nom ou le type',
                  onTap: () {
                    Navigator.pop(ctx);
                    _showEditDialog(place);
                  },
                ),
                _buildActionTile(
                  ctx,
                  icon: Icons.delete_outline_rounded,
                  label: 'Supprimer',
                  color: AppTheme.errorRed,
                  onTap: () async {
                    Navigator.pop(ctx);
                    final confirm = await showDialog<bool>(
                      context: context,
                      builder: (c) => AlertDialog(
                        title: Text('Supprimer ?',
                            style: GoogleFonts.poppins(
                                fontWeight: FontWeight.w700)),
                        content: Text(
                          '${place.name} sera retiré de vos favoris.',
                          style: GoogleFonts.poppins(),
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(c, false),
                            child: Text('Annuler',
                                style: GoogleFonts.poppins(
                                    color: AppTheme.grey600)),
                          ),
                          ElevatedButton(
                            onPressed: () => Navigator.pop(c, true),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppTheme.errorRed,
                              foregroundColor: Theme.of(c).colorScheme.onError,
                            ),
                            child: Text('Supprimer',
                                style: GoogleFonts.poppins(
                                    fontWeight: FontWeight.w600)),
                          ),
                        ],
                      ),
                    );
                    if (confirm == true) {
                      await SavedPlacesService.deletePlace(place.id);
                      if (mounted) await _loadPlaces();
                    }
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildActionTile(
    BuildContext context, {
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    Color? color,
  }) {
    final c = color ?? AppTheme.primaryOrange;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 4),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: c.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, color: c, size: 22),
              ),
              const SizedBox(width: 16),
              Text(
                label,
                style: GoogleFonts.poppins(
                  fontSize: 15,
                  fontWeight: FontWeight.w500,
                  color: Theme.of(context).colorScheme.onSurface,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showEditDialog(SavedPlace place) {
    final nameController = TextEditingController(text: place.name);
    PlaceType selectedType = place.placeType;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) {
          return Padding(
            padding: EdgeInsets.only(
              bottom: MediaQuery.of(ctx).viewInsets.bottom,
            ),
            child: Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: Theme.of(ctx).colorScheme.surface,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Modifier le lieu',
                    style: GoogleFonts.poppins(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      color: Theme.of(ctx).colorScheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 20),
                  TextField(
                    controller: nameController,
                    decoration: InputDecoration(
                      labelText: 'Nom du lieu',
                      hintText: 'Ex: Maison, Travail',
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(
                            color: AppTheme.primaryOrange, width: 2),
                      ),
                    ),
                    style: GoogleFonts.poppins(fontSize: 16),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    'Type de lieu',
                    style: GoogleFonts.poppins(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: Theme.of(ctx).colorScheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: PlaceType.values.map((type) {
                      final isSelected = selectedType == type;
                      return ChoiceChip(
                        label: Text(_labelForType(type)),
                        selected: isSelected,
                        onSelected: (selected) {
                          if (selected) {
                            setModalState(() => selectedType = type);
                          }
                        },
                        selectedColor: _colorForType(type).withOpacity(0.2),
                        backgroundColor: AppTheme.grey100,
                        labelStyle: GoogleFonts.poppins(
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                          color: isSelected
                              ? _colorForType(type)
                              : Theme.of(ctx).colorScheme.onSurface,
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 24),
                  Row(
                    children: [
                      Expanded(
                        child: TextButton(
                          onPressed: () => Navigator.pop(ctx),
                          child: Text(
                            'Annuler',
                            style: GoogleFonts.poppins(
                              fontWeight: FontWeight.w600,
                              color: AppTheme.grey600,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: ElevatedButton(
                          onPressed: () async {
                            final name = nameController.text.trim();
                            if (name.isEmpty) return;
                            await SavedPlacesService.updatePlace(
                              place.id,
                              newName: name,
                              newPlaceType: selectedType,
                            );
                            if (mounted) {
                              Navigator.pop(ctx);
                              await _loadPlaces();
                            }
                          },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppTheme.primaryOrange,
                            foregroundColor: Theme.of(ctx).colorScheme.onPrimary,
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          child: Text(
                            'Enregistrer',
                            style: GoogleFonts.poppins(
                                fontWeight: FontWeight.w600),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
