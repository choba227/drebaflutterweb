import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:geolocator/geolocator.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/services/bus_company_service.dart';
import '../../../../core/services/niger_locations_service.dart';
import '../../../../core/services/location_service.dart';
import '../../../../core/services/firestore_service.dart';
import '../../../../core/services/session_service.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/responsive_helper.dart';

/// Formulaire de réservation bus pour une compagnie Firestore (profil sans ticketFormUrl).
/// Cohérent avec [BusBookingPage] (TransportCompany) : mêmes champs et même collection busBookings.
class BusCompanyBookingPage extends StatefulWidget {
  final String companyId;

  const BusCompanyBookingPage({super.key, required this.companyId});

  @override
  State<BusCompanyBookingPage> createState() => _BusCompanyBookingPageState();
}

class _BusCompanyBookingPageState extends State<BusCompanyBookingPage> {
  final _formKey = GlobalKey<FormState>();
  final _firstNameController = TextEditingController();
  final _lastNameController = TextEditingController();
  final _phoneController = TextEditingController();

  final _busService = BusCompanyService();
  final _firestore = FirestoreService();

  BusCompany? _company;
  bool _loadingCompany = true;
  String? _loadError;

  NigerLocation? _selectedDeparture;
  NigerLocation? _selectedDestination;
  Position? _currentPosition;
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    _loadCompany();
    _getCurrentLocation();
  }

  Future<void> _loadCompany() async {
    final company = await _busService.getBusCompanyById(widget.companyId);
    if (!mounted) return;
    setState(() {
      _company = company;
      _loadingCompany = false;
      _loadError = company == null ? 'Compagnie introuvable ou inactive.' : null;
    });
  }

  Future<void> _getCurrentLocation() async {
    try {
      final position = await LocationService.getCurrentPosition();
      if (mounted && position != null) {
        setState(() {
          _currentPosition = position;
          _selectedDeparture =
              NigerLocationsService.findNearestLocation(
                  position.latitude, position.longitude);
        });
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    _firstNameController.dispose();
    _lastNameController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  Future<void> _submitBooking() async {
    if (_company == null || !_formKey.currentState!.validate()) return;
    if (_selectedDestination == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Veuillez sélectionner une destination'),
          backgroundColor: AppTheme.errorRed,
        ),
      );
      return;
    }

    setState(() => _isSubmitting = true);
    try {
      final clientPhone = await SessionService.getClientPhoneE164();
      final bookingData = {
        'companyId': _company!.id,
        'companyName': _company!.name,
        'firstName': _firstNameController.text.trim(),
        'lastName': _lastNameController.text.trim(),
        'phone': _phoneController.text.trim(),
        'departure': _selectedDeparture?.name ?? 'Non spécifié',
        'departureId': _selectedDeparture?.id,
        'destination': _selectedDestination!.name,
        'destinationId': _selectedDestination!.id,
        'status': 'pending',
        'createdAt': DateTime.now().toIso8601String(),
        if (clientPhone != null && clientPhone.isNotEmpty) 'clientPhone': clientPhone,
        'currentLocation': _currentPosition != null
            ? {
                'latitude': _currentPosition!.latitude,
                'longitude': _currentPosition!.longitude,
              }
            : null,
      };

      await _firestore.createBusBooking(bookingData);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Réservation envoyée à ${_company!.name}'),
            backgroundColor: AppTheme.successGreen,
          ),
        );
        context.pop();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Erreur: $e'),
            backgroundColor: AppTheme.errorRed,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final scaffoldBg = isDark ? AppTheme.darkScaffold : Colors.white;

    if (_loadingCompany) {
      return Scaffold(
        backgroundColor: scaffoldBg,
        appBar: AppBar(
          title: Text(
            'Réservation bus',
            style: GoogleFonts.poppins(fontWeight: FontWeight.w600),
          ),
          backgroundColor: scaffoldBg,
          elevation: 0,
          foregroundColor: isDark ? AppTheme.darkAccentYellow : AppTheme.primaryBlack,
        ),
        body: const Center(
          child: CircularProgressIndicator(color: AppTheme.accentGold),
        ),
      );
    }

    if (_loadError != null || _company == null) {
      return Scaffold(
        backgroundColor: scaffoldBg,
        appBar: AppBar(
          title: Text(
            'Réservation bus',
            style: GoogleFonts.poppins(fontWeight: FontWeight.w600),
          ),
          backgroundColor: scaffoldBg,
          elevation: 0,
          foregroundColor: isDark ? AppTheme.darkAccentYellow : AppTheme.primaryBlack,
        ),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.error_outline, size: 64, color: AppTheme.errorRed),
                const SizedBox(height: 16),
                Text(
                  _loadError ?? 'Compagnie introuvable.',
                  textAlign: TextAlign.center,
                  style: GoogleFonts.poppins(
                    fontSize: 16,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 24),
                FilledButton(
                  onPressed: () => context.pop(),
                  child: const Text('Retour'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final c = _company!;
    return Scaffold(
      backgroundColor: scaffoldBg,
      appBar: AppBar(
        title: Text(
          'Réservation - ${c.name}',
          style: GoogleFonts.poppins(fontWeight: FontWeight.w600),
        ),
        backgroundColor: scaffoldBg,
        elevation: 0,
        foregroundColor: isDark ? AppTheme.darkAccentYellow : AppTheme.primaryBlack,
        actions: c.phone != null && c.phone!.isNotEmpty
            ? [
                IconButton(
                  icon: const Icon(Icons.phone),
                  onPressed: () async {
                    final uri = Uri.parse('tel:${c.phone}');
                    if (await canLaunchUrl(uri)) {
                      await launchUrl(uri);
                    }
                  },
                  tooltip: 'Appeler la compagnie',
                ),
              ]
            : null,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: ResponsiveHelper.containerPadding(context),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildCompanyHeader(context, c, isDark),
                SizedBox(height: ResponsiveHelper.sectionSpacing(context)),
                Text(
                  'Informations personnelles',
                  style: GoogleFonts.poppins(
                    fontSize: ResponsiveHelper.subtitleFontSize(context),
                    fontWeight: FontWeight.w700,
                    color: isDark ? AppTheme.darkTextSecondary : AppTheme.primaryBlack,
                  ),
                ),
                SizedBox(height: ResponsiveHelper.itemSpacing(context)),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _firstNameController,
                        decoration: InputDecoration(
                          labelText: 'Prénom *',
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(
                                ResponsiveHelper.borderRadius(context)),
                          ),
                        ),
                        textCapitalization: TextCapitalization.words,
                        validator: (v) =>
                            (v == null || v.trim().isEmpty) ? 'Prénom requis' : null,
                      ),
                    ),
                    SizedBox(width: ResponsiveHelper.itemSpacing(context)),
                    Expanded(
                      child: TextFormField(
                        controller: _lastNameController,
                        decoration: InputDecoration(
                          labelText: 'Nom *',
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(
                                ResponsiveHelper.borderRadius(context)),
                          ),
                        ),
                        textCapitalization: TextCapitalization.words,
                        validator: (v) =>
                            (v == null || v.trim().isEmpty) ? 'Nom requis' : null,
                      ),
                    ),
                  ],
                ),
                SizedBox(height: ResponsiveHelper.itemSpacing(context)),
                TextFormField(
                  controller: _phoneController,
                  decoration: InputDecoration(
                    labelText: 'Numéro de téléphone *',
                    prefixText: '+227 ',
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(
                          ResponsiveHelper.borderRadius(context)),
                    ),
                  ),
                  keyboardType: TextInputType.phone,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(8),
                  ],
                  validator: (v) {
                    if (v == null || v.trim().isEmpty) return 'Numéro requis';
                    if (v.trim().length != 8) return '8 chiffres requis';
                    return null;
                  },
                ),
                SizedBox(height: ResponsiveHelper.sectionSpacing(context)),
                Text(
                  'Départ',
                  style: GoogleFonts.poppins(
                    fontSize: ResponsiveHelper.subtitleFontSize(context),
                    fontWeight: FontWeight.w700,
                    color: isDark ? AppTheme.darkTextSecondary : AppTheme.primaryBlack,
                  ),
                ),
                SizedBox(height: ResponsiveHelper.itemSpacing(context)),
                _buildLocationSelector(
                  context,
                  label: 'Ville de départ',
                  location: _selectedDeparture,
                  onTap: () => _showLocationPicker(context, isDeparture: true),
                  isDark: isDark,
                ),
                SizedBox(height: ResponsiveHelper.sectionSpacing(context)),
                Text(
                  'Destination',
                  style: GoogleFonts.poppins(
                    fontSize: ResponsiveHelper.subtitleFontSize(context),
                    fontWeight: FontWeight.w700,
                    color: isDark ? AppTheme.darkTextSecondary : AppTheme.primaryBlack,
                  ),
                ),
                SizedBox(height: ResponsiveHelper.itemSpacing(context)),
                _buildLocationSelector(
                  context,
                  label: 'Ville de destination',
                  location: _selectedDestination,
                  onTap: () => _showLocationPicker(context, isDeparture: false),
                  isDark: isDark,
                ),
                SizedBox(height: ResponsiveHelper.sectionSpacing(context) * 1.5),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: _isSubmitting ? null : _submitBooking,
                    style: FilledButton.styleFrom(
                      backgroundColor: AppTheme.accentGold,
                      foregroundColor: AppTheme.primaryBlack,
                      padding: EdgeInsets.symmetric(
                        vertical: ResponsiveHelper.verticalPadding(context) * 1.2,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(
                            ResponsiveHelper.borderRadius(context) * 1.2),
                      ),
                    ),
                    child: _isSubmitting
                        ? const SizedBox(
                            height: 20,
                            width: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                            ),
                          )
                        : Text(
                            'Réserver',
                            style: GoogleFonts.poppins(
                              fontSize: ResponsiveHelper.bodyFontSize(context),
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                  ),
                ),
                SizedBox(height: ResponsiveHelper.sectionSpacing(context)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCompanyHeader(
      BuildContext context, BusCompany c, bool isDark) {
    final borderRadius = ResponsiveHelper.borderRadius(context);
    final padding = ResponsiveHelper.spacing(context);
    final cardBg = isDark
        ? AppTheme.darkSurfaceContainer
        : AppTheme.accentGold.withOpacity(0.1);
    final borderColor = isDark
        ? AppTheme.darkBorder
        : AppTheme.accentGold.withOpacity(0.3);

    return Container(
      padding: EdgeInsets.all(padding * 1.5),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(borderRadius * 1.2),
        border: Border.all(color: borderColor, width: ResponsiveHelper.borderWidth(context)),
      ),
      child: Row(
        children: [
          if (c.imageUrl != null && c.imageUrl!.isNotEmpty)
            ClipRRect(
              borderRadius: BorderRadius.circular(borderRadius),
              child: Image.network(
                c.imageUrl!,
                width: 60,
                height: 60,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => _busIconBox(context, borderRadius),
              ),
            )
          else
            _busIconBox(context, borderRadius),
          SizedBox(width: padding * 1.2),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  c.name,
                  style: GoogleFonts.poppins(
                    fontSize: ResponsiveHelper.subtitleFontSize(context),
                    fontWeight: FontWeight.w700,
                    color: isDark ? null : AppTheme.primaryBlack,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _busIconBox(BuildContext context, double borderRadius) {
    return Container(
      width: 60,
      height: 60,
      decoration: BoxDecoration(
        color: AppTheme.accentGold,
        borderRadius: BorderRadius.circular(borderRadius),
      ),
      child: const Icon(Icons.directions_bus, color: Colors.black87, size: 30),
    );
  }

  Widget _buildLocationSelector(
    BuildContext context, {
    required String label,
    required NigerLocation? location,
    required VoidCallback onTap,
    required bool isDark,
  }) {
    final borderRadius = ResponsiveHelper.borderRadius(context);
    final bodySize = ResponsiveHelper.bodyFontSize(context);
    final surface = isDark ? AppTheme.darkSurfaceContainer : Colors.white;
    final borderColor = isDark ? AppTheme.darkBorder : AppTheme.grey200;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(borderRadius * 1.2),
      child: Container(
        padding: EdgeInsets.all(ResponsiveHelper.spacing(context) * 1.2),
        decoration: BoxDecoration(
          color: surface,
          borderRadius: BorderRadius.circular(borderRadius * 1.2),
          border: Border.all(color: borderColor, width: ResponsiveHelper.borderWidth(context)),
        ),
        child: Row(
          children: [
            Icon(Icons.location_on, color: AppTheme.accentGold,
                size: ResponsiveHelper.iconSize(context)),
            SizedBox(width: ResponsiveHelper.spacing(context)),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: GoogleFonts.poppins(
                      fontSize: bodySize * 0.85,
                      fontWeight: FontWeight.w500,
                      color: AppTheme.grey600,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    location?.name ?? 'Sélectionner',
                    style: GoogleFonts.poppins(
                      fontSize: bodySize,
                      fontWeight: FontWeight.w600,
                      color: location != null
                          ? (isDark ? AppTheme.darkTextSecondary : AppTheme.primaryBlack)
                          : AppTheme.grey400,
                    ),
                  ),
                ],
              ),
            ),
            Icon(Icons.arrow_forward_ios, size: 16, color: AppTheme.grey400),
          ],
        ),
      ),
    );
  }

  void _showLocationPicker(BuildContext context, {required bool isDeparture}) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => _LocationPickerSheet(
        isDeparture: isDeparture,
        currentLocation: isDeparture ? _selectedDeparture : _selectedDestination,
        onLocationSelected: (location) {
          setState(() {
            if (isDeparture) {
              _selectedDeparture = location;
            } else {
              _selectedDestination = location;
            }
          });
          Navigator.pop(ctx);
        },
      ),
    );
  }
}

// Reuse the same location picker as BusBookingPage (Niger).
class _LocationPickerSheet extends StatefulWidget {
  final bool isDeparture;
  final NigerLocation? currentLocation;
  final void Function(NigerLocation) onLocationSelected;

  const _LocationPickerSheet({
    required this.isDeparture,
    required this.currentLocation,
    required this.onLocationSelected,
  });

  @override
  State<_LocationPickerSheet> createState() => _LocationPickerSheetState();
}

class _LocationPickerSheetState extends State<_LocationPickerSheet> {
  final _searchController = TextEditingController();
  List<NigerLocation> _displayedLocations = [];

  @override
  void initState() {
    super.initState();
    _loadLocations();
    _searchController.addListener(_onSearchChanged);
  }

  @override
  void dispose() {
    _searchController.removeListener(_onSearchChanged);
    _searchController.dispose();
    super.dispose();
  }

  void _loadLocations() {
    setState(() {
      _displayedLocations = [
        ...NigerLocationsService.getRegions(),
        ...NigerLocationsService.getDepartments(),
      ];
    });
  }

  void _onSearchChanged() {
    final query = _searchController.text;
    if (query.isEmpty) {
      _loadLocations();
      return;
    }
    final all = [
      ...NigerLocationsService.getRegions(),
      ...NigerLocationsService.getDepartments(),
    ];
    setState(() {
      _displayedLocations = all
          .where((l) => l.name.toLowerCase().contains(query.toLowerCase()))
          .toList();
    });
  }

  @override
  Widget build(BuildContext context) {
    final borderRadius = ResponsiveHelper.borderRadius(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final surface = isDark ? AppTheme.darkSurfaceContainer : Colors.white;

    return Container(
      height: MediaQuery.of(context).size.height * 0.8,
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.only(
          topLeft: Radius.circular(borderRadius * 2),
          topRight: Radius.circular(borderRadius * 2),
        ),
      ),
      child: Column(
        children: [
          Container(
            margin: const EdgeInsets.symmetric(vertical: 12),
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: AppTheme.grey300,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          Padding(
            padding: EdgeInsets.symmetric(
              horizontal: ResponsiveHelper.horizontalPadding(context),
              vertical: ResponsiveHelper.verticalPadding(context),
            ),
            child: Row(
              children: [
                Text(
                  widget.isDeparture
                      ? 'Sélectionner le départ'
                      : 'Sélectionner la destination',
                  style: GoogleFonts.poppins(
                    fontSize: ResponsiveHelper.subtitleFontSize(context),
                    fontWeight: FontWeight.w700,
                    color: isDark ? AppTheme.darkTextSecondary : AppTheme.primaryBlack,
                  ),
                ),
                const Spacer(),
                IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
          ),
          Padding(
            padding: EdgeInsets.symmetric(
              horizontal: ResponsiveHelper.horizontalPadding(context),
            ),
            child: TextField(
              controller: _searchController,
              decoration: InputDecoration(
                hintText: 'Rechercher une ville...',
                prefixIcon: const Icon(Icons.search),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(borderRadius),
                ),
              ),
            ),
          ),
          SizedBox(height: ResponsiveHelper.itemSpacing(context)),
          Expanded(
            child: ListView.builder(
              padding: EdgeInsets.symmetric(
                horizontal: ResponsiveHelper.horizontalPadding(context),
              ),
              itemCount: _displayedLocations.length,
              itemBuilder: (context, index) {
                final location = _displayedLocations[index];
                final isSelected = widget.currentLocation?.id == location.id;
                return ListTile(
                  leading: Icon(
                    location.type == 'region'
                        ? Icons.location_city
                        : Icons.location_on,
                    color: AppTheme.accentGold,
                  ),
                  title: Text(
                    location.name,
                    style: GoogleFonts.poppins(
                      fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                    ),
                  ),
                  subtitle: location.type == 'department' && location.parentId != null
                      ? Text(
                          NigerLocationsService.findLocationById(location.parentId!)
                              ?.name ??
                              '',
                          style: GoogleFonts.poppins(
                            fontSize: ResponsiveHelper.bodyFontSize(context) * 0.85,
                            color: AppTheme.grey600,
                          ),
                        )
                      : null,
                  trailing: isSelected
                      ? const Icon(Icons.check_circle, color: AppTheme.accentGold)
                      : null,
                  onTap: () => widget.onLocationSelected(location),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
