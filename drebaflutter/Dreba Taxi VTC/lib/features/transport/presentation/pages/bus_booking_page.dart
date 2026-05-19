import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:geolocator/geolocator.dart';
import '../../../../core/models/transport_company_model.dart';
import '../../../../core/services/niger_locations_service.dart';
import '../../../../core/services/location_service.dart';
import '../../../../core/services/firestore_service.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/responsive_helper.dart';

class BusBookingPage extends StatefulWidget {
  final TransportCompany company;

  const BusBookingPage({
    super.key,
    required this.company,
  });

  @override
  State<BusBookingPage> createState() => _BusBookingPageState();
}

class _BusBookingPageState extends State<BusBookingPage> {
  final _formKey = GlobalKey<FormState>();
  final _firstNameController = TextEditingController();
  final _lastNameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _searchController = TextEditingController();
  
  final _firestore = FirestoreService();
  
  NigerLocation? _selectedDeparture;
  NigerLocation? _selectedDestination;
  Position? _currentPosition;
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _getCurrentLocation();
  }

  @override
  void dispose() {
    _firstNameController.dispose();
    _lastNameController.dispose();
    _phoneController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _getCurrentLocation() async {
    try {
      final position = await LocationService.getCurrentPosition();
      if (mounted && position != null) {
        setState(() {
          _currentPosition = position;
        });
        
        // Trouver la localisation la plus proche
        final nearestLocation = NigerLocationsService.findNearestLocation(
          position.latitude,
          position.longitude,
        );
        
        if (nearestLocation != null) {
          setState(() {
            _selectedDeparture = nearestLocation;
          });
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Erreur de localisation: $e'),
            backgroundColor: AppTheme.errorRed,
          ),
        );
      }
    }
  }

  Future<void> _submitBooking() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    if (_selectedDestination == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Veuillez sélectionner une destination'),
          backgroundColor: AppTheme.errorRed,
        ),
      );
      return;
    }

    setState(() => _isLoading = true);

    try {
      final bookingData = {
        'companyId': widget.company.id,
        'companyName': widget.company.name,
        'firstName': _firstNameController.text.trim(),
        'lastName': _lastNameController.text.trim(),
        'phone': _phoneController.text.trim(),
        'departure': _selectedDeparture?.name ?? 'Non spécifié',
        'departureId': _selectedDeparture?.id,
        'destination': _selectedDestination!.name,
        'destinationId': _selectedDestination!.id,
        'status': 'pending',
        'createdAt': DateTime.now().toIso8601String(),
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
            content: Text('Réservation envoyée à ${widget.company.name}'),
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
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        title: Text(
          'Réservation - ${widget.company.name}',
          style: GoogleFonts.poppins(
            fontWeight: FontWeight.w600,
          ),
        ),
        backgroundColor: Colors.white,
        elevation: 0,
        foregroundColor: AppTheme.primaryBlack,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: ResponsiveHelper.containerPadding(context),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // En-tête de la compagnie
                _buildCompanyHeader(context),
                SizedBox(height: ResponsiveHelper.sectionSpacing(context)),
                
                // Formulaire
                Text(
                  'Informations personnelles',
                  style: GoogleFonts.poppins(
                    fontSize: ResponsiveHelper.subtitleFontSize(context),
                    fontWeight: FontWeight.w700,
                    color: AppTheme.primaryBlack,
                  ),
                ),
                SizedBox(height: ResponsiveHelper.itemSpacing(context)),
                
                // Nom et Prénom
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _firstNameController,
                        decoration: InputDecoration(
                          labelText: 'Prénom *',
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(
                              ResponsiveHelper.borderRadius(context),
                            ),
                          ),
                        ),
                        textCapitalization: TextCapitalization.words,
                        validator: (value) {
                          if (value == null || value.isEmpty) {
                            return 'Prénom requis';
                          }
                          return null;
                        },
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
                              ResponsiveHelper.borderRadius(context),
                            ),
                          ),
                        ),
                        textCapitalization: TextCapitalization.words,
                        validator: (value) {
                          if (value == null || value.isEmpty) {
                            return 'Nom requis';
                          }
                          return null;
                        },
                      ),
                    ),
                  ],
                ),
                SizedBox(height: ResponsiveHelper.itemSpacing(context)),
                
                // Numéro de téléphone
                TextFormField(
                  controller: _phoneController,
                  decoration: InputDecoration(
                    labelText: 'Numéro de téléphone *',
                    prefixText: '+227 ',
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(
                        ResponsiveHelper.borderRadius(context),
                      ),
                    ),
                  ),
                  keyboardType: TextInputType.phone,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(8),
                  ],
                  validator: (value) {
                    if (value == null || value.isEmpty) {
                      return 'Numéro requis';
                    }
                    if (value.length != 8) {
                      return '8 chiffres requis';
                    }
                    return null;
                  },
                ),
                SizedBox(height: ResponsiveHelper.sectionSpacing(context)),
                
                // Départ
                Text(
                  'Départ',
                  style: GoogleFonts.poppins(
                    fontSize: ResponsiveHelper.subtitleFontSize(context),
                    fontWeight: FontWeight.w700,
                    color: AppTheme.primaryBlack,
                  ),
                ),
                SizedBox(height: ResponsiveHelper.itemSpacing(context)),
                _buildLocationSelector(
                  context,
                  label: 'Ville de départ',
                  location: _selectedDeparture,
                  onTap: () => _showLocationPicker(context, isDeparture: true),
                ),
                SizedBox(height: ResponsiveHelper.sectionSpacing(context)),
                
                // Destination
                Text(
                  'Destination',
                  style: GoogleFonts.poppins(
                    fontSize: ResponsiveHelper.subtitleFontSize(context),
                    fontWeight: FontWeight.w700,
                    color: AppTheme.primaryBlack,
                  ),
                ),
                SizedBox(height: ResponsiveHelper.itemSpacing(context)),
                _buildLocationSelector(
                  context,
                  label: 'Ville de destination',
                  location: _selectedDestination,
                  onTap: () => _showLocationPicker(context, isDeparture: false),
                ),
                SizedBox(height: ResponsiveHelper.sectionSpacing(context) * 1.5),
                
                // Bouton de soumission
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: _isLoading ? null : _submitBooking,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.primaryBlack,
                      foregroundColor: Colors.white,
                      padding: EdgeInsets.symmetric(
                        vertical: ResponsiveHelper.verticalPadding(context) * 1.2,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(
                          ResponsiveHelper.borderRadius(context) * 1.2,
                        ),
                      ),
                    ),
                    child: _isLoading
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

  Widget _buildCompanyHeader(BuildContext context) {
    final borderRadius = ResponsiveHelper.borderRadius(context);
    final padding = ResponsiveHelper.spacing(context);
    
    return Container(
      padding: EdgeInsets.all(padding * 1.5),
      decoration: BoxDecoration(
        color: AppTheme.primaryGreen.withOpacity(0.1),
        borderRadius: BorderRadius.circular(borderRadius * 1.2),
        border: Border.all(
          color: AppTheme.primaryGreen.withOpacity(0.3),
          width: ResponsiveHelper.borderWidth(context),
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 60,
            height: 60,
            decoration: BoxDecoration(
              color: AppTheme.primaryGreen,
              borderRadius: BorderRadius.circular(borderRadius),
            ),
            child: Icon(
              Icons.directions_bus,
              color: Colors.white,
              size: 30,
            ),
          ),
          SizedBox(width: padding * 1.2),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.company.name,
                  style: GoogleFonts.poppins(
                    fontSize: ResponsiveHelper.subtitleFontSize(context),
                    fontWeight: FontWeight.w700,
                    color: AppTheme.primaryBlack,
                  ),
                ),
                if (widget.company.description.isNotEmpty)
                  Text(
                    widget.company.description,
                    style: GoogleFonts.poppins(
                      fontSize: ResponsiveHelper.bodyFontSize(context) * 0.9,
                      color: AppTheme.grey600,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLocationSelector(
    BuildContext context, {
    required String label,
    required NigerLocation? location,
    required VoidCallback onTap,
  }) {
    final borderRadius = ResponsiveHelper.borderRadius(context);
    final bodySize = ResponsiveHelper.bodyFontSize(context);
    
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(borderRadius * 1.2),
      child: Container(
        padding: EdgeInsets.all(ResponsiveHelper.spacing(context) * 1.2),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(borderRadius * 1.2),
          border: Border.all(
            color: AppTheme.grey200,
            width: ResponsiveHelper.borderWidth(context),
          ),
          boxShadow: ResponsiveHelper.cardShadows(context),
        ),
        child: Row(
          children: [
            Icon(
              Icons.location_on,
              color: AppTheme.primaryGreen,
              size: ResponsiveHelper.iconSize(context),
            ),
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
                  SizedBox(height: 4),
                  Text(
                    location?.name ?? 'Sélectionner',
                    style: GoogleFonts.poppins(
                      fontSize: bodySize,
                      fontWeight: FontWeight.w600,
                      color: location != null
                          ? AppTheme.primaryBlack
                          : AppTheme.grey400,
                    ),
                  ),
                ],
              ),
            ),
            Icon(
              Icons.arrow_forward_ios,
              size: 16,
              color: AppTheme.grey400,
            ),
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
      builder: (context) => _LocationPickerSheet(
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
          Navigator.pop(context);
        },
      ),
    );
  }
}

class _LocationPickerSheet extends StatefulWidget {
  final bool isDeparture;
  final NigerLocation? currentLocation;
  final Function(NigerLocation) onLocationSelected;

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
  final String _selectedRegion = '';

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
    if (_selectedRegion.isEmpty) {
      setState(() {
        _displayedLocations = [
          ...NigerLocationsService.getRegions(),
          ...NigerLocationsService.getDepartments(),
        ];
      });
    } else {
      setState(() {
        _displayedLocations = NigerLocationsService.getDepartmentsByRegion(_selectedRegion);
      });
    }
  }

  void _onSearchChanged() {
    final query = _searchController.text;
    if (query.isEmpty) {
      _loadLocations();
      return;
    }

    final results = <NigerLocation>[];
    final allLocations = [
      ...NigerLocationsService.getRegions(),
      ...NigerLocationsService.getDepartments(),
    ];

    for (var location in allLocations) {
      if (location.name.toLowerCase().contains(query.toLowerCase())) {
        results.add(location);
      }
    }

    setState(() {
      _displayedLocations = results;
    });
  }

  @override
  Widget build(BuildContext context) {
    final borderRadius = ResponsiveHelper.borderRadius(context);
    
    return Container(
      height: MediaQuery.of(context).size.height * 0.8,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.only(
          topLeft: Radius.circular(borderRadius * 2),
          topRight: Radius.circular(borderRadius * 2),
        ),
      ),
      child: Column(
        children: [
          // Handle
          Container(
            margin: EdgeInsets.symmetric(vertical: 12),
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: AppTheme.grey300,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          
          // Titre
          Padding(
            padding: EdgeInsets.symmetric(
              horizontal: ResponsiveHelper.horizontalPadding(context),
              vertical: ResponsiveHelper.verticalPadding(context),
            ),
            child: Row(
              children: [
                Text(
                  widget.isDeparture ? 'Sélectionner le départ' : 'Sélectionner la destination',
                  style: GoogleFonts.poppins(
                    fontSize: ResponsiveHelper.subtitleFontSize(context),
                    fontWeight: FontWeight.w700,
                    color: AppTheme.primaryBlack,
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
          
          // Barre de recherche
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
          
          // Liste des localisations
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
                    location.type == 'region' ? Icons.location_city : Icons.location_on,
                    color: AppTheme.primaryGreen,
                  ),
                  title: Text(
                    location.name,
                    style: GoogleFonts.poppins(
                      fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                    ),
                  ),
                  subtitle: location.type == 'department' && location.parentId != null
                      ? Text(
                          NigerLocationsService.findLocationById(location.parentId!)?.name ?? '',
                          style: GoogleFonts.poppins(
                            fontSize: ResponsiveHelper.bodyFontSize(context) * 0.85,
                            color: AppTheme.grey600,
                          ),
                        )
                      : null,
                  trailing: isSelected
                      ? Icon(Icons.check_circle, color: AppTheme.primaryGreen)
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
