import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../core/services/address_search_service.dart';
import '../../../../core/services/firestore_service.dart';
import '../../../../core/services/location_service.dart';
import '../../../../core/services/session_service.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/haptic_feedback_helper.dart';

/// Couleur principale accueil DREBA
const Color _kOrange = Color(0xFFEDAE10);

/// Accueil client : même header (barre d'adresse), même CTA en bas, fond blanc,
/// contenu expérience DREBA (textes, icônes, style Uber version DREBA). Pas de carte.
class ClientHomePage extends StatefulWidget {
  const ClientHomePage({super.key});

  @override
  State<ClientHomePage> createState() => _ClientHomePageState();
}

class _ClientHomePageState extends State<ClientHomePage>
    with AutomaticKeepAliveClientMixin {
  final TextEditingController _pickupController = TextEditingController();
  double? _pickupLat;
  double? _pickupLng;
  String _pickupAddress = '';
  List<AddressSuggestion> _pickupSuggestions = [];
  bool _showPickupSuggestions = false;
  bool _isMyPositionLoading = false;
  bool _isSearching = false;
  Timer? _searchDebounce;

  static const double _designWidth = 393;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _initPickupFromCache();
  }

  void _initPickupFromCache() {
    final cached = LocationService.cachedPosition;
    if (cached != null) {
      _pickupLat = cached.latitude;
      _pickupLng = cached.longitude;
      _pickupAddress = 'Ma position';
      _pickupController.text = 'Ma position';
    }
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _pickupController.dispose();
    super.dispose();
  }

  Future<void> _useMyPositionAsPickup() async {
    if (_isMyPositionLoading) return;
    if (!mounted) return;
    setState(() => _isMyPositionLoading = true);
    try {
      final pos = await LocationService.getCurrentPosition();
      if (!mounted) return;
      if (pos != null) {
        String addr = 'Ma position';
        try {
          final address = await LocationService.getAddressFromCoordinates(
            pos.latitude,
            pos.longitude,
          );
          if (address.isNotEmpty && address != 'Erreur de géocodage') {
            addr = address;
          }
        } catch (e) {
          // Garder "Ma position" si le géocodage échoue
        }
        if (mounted) {
          setState(() {
            _pickupLat = pos.latitude;
            _pickupLng = pos.longitude;
            _pickupAddress = addr;
            _pickupController.text = addr;
            _pickupSuggestions = [];
            _showPickupSuggestions = false;
          });
        }
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Impossible d\'obtenir votre position. Vérifiez les permissions de localisation.'),
              backgroundColor: AppTheme.errorRed,
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Erreur de localisation: ${e.toString()}'),
            backgroundColor: AppTheme.errorRed,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isMyPositionLoading = false);
    }
  }

  Future<void> _searchPickup(String query) async {
    // Annuler la recherche précédente si elle existe
    _searchDebounce?.cancel();
    
    final trimmedQuery = query.trim();
    if (trimmedQuery.length < 2) {
      if (mounted) {
        setState(() {
          _pickupSuggestions = [];
          _showPickupSuggestions = false;
          _isSearching = false;
        });
      }
      return;
    }
    
    // Afficher l'état de recherche immédiatement
    if (mounted) {
      setState(() {
        _isSearching = true;
        _showPickupSuggestions = true;
      });
    }
    
    // Debounce : attendre 300ms avant de rechercher pour éviter les recherches multiples
    _searchDebounce = Timer(const Duration(milliseconds: 300), () async {
      if (!mounted) return;
      try {
        final list = await AddressSearchService.searchAddresses(trimmedQuery);
        if (mounted) {
          setState(() {
            _pickupSuggestions = list;
            _showPickupSuggestions = list.isNotEmpty;
            _isSearching = false;
          });
        }
      } catch (e) {
        // Ignorer les erreurs silencieusement - ne pas polluer le TextField
        if (mounted) {
          setState(() {
            _pickupSuggestions = [];
            _showPickupSuggestions = false;
            _isSearching = false;
          });
        }
      }
    });
  }

  void _selectPickupSuggestion(AddressSuggestion s) {
    setState(() {
      _pickupAddress = s.address;
      _pickupController.text = s.address;
      _pickupLat = s.latitude;
      _pickupLng = s.longitude;
      _pickupSuggestions = [];
      _showPickupSuggestions = false;
    });
  }

  Future<void> _goToReservation() async {
    try {
      final clientPhoneE164 = await SessionService.getClientPhoneE164();
      if (clientPhoneE164 != null) {
        final active =
            await FirestoreService().getActiveClientBooking(clientPhoneE164);
        if (active != null && active.bookingId != null) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text(
                  'Vous avez déjà une course en attente ou en cours. Terminez-la ou annulez-la avant de réserver.',
                ),
                backgroundColor: AppTheme.primaryOrange,
                duration: Duration(seconds: 3),
              ),
            );
          }
          return;
        }
      }
    } catch (_) {}

    double? lat = _pickupLat;
    double? lng = _pickupLng;
    String address = _pickupAddress;

    final cached = LocationService.cachedPosition;
    if (lat == null && cached != null) {
      lat = cached.latitude;
      lng = cached.longitude;
      address = _pickupController.text.trim().isEmpty ? 'Ma position' : _pickupController.text.trim();
    }

    if (lat == null || lng == null) {
      setState(() => _isMyPositionLoading = true);
      try {
        final pos = await LocationService.getCurrentPosition();
        if (mounted && pos != null) {
          lat = pos.latitude;
          lng = pos.longitude;
          address = 'Ma position';
          try {
            address = await LocationService.getAddressFromCoordinates(
              pos.latitude,
              pos.longitude,
            );
          } catch (_) {}
        }
      } finally {
        if (mounted) setState(() => _isMyPositionLoading = false);
      }
    }

    if (lat == null || lng == null) {
      if (kIsWeb) {
        lat = LocationService.fallbackLatitude;
        lng = LocationService.fallbackLongitude;
        address = 'Niamey — indiquez votre adresse de départ';
      } else {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Activez la localisation pour continuer.'),
            backgroundColor: AppTheme.errorRed,
          ),
        );
        return;
      }
    }

    context.push('/reservation', extra: {
      'initialPickup': {
        'latitude': lat,
        'longitude': lng,
        'address': address,
      },
    });
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final scaleW = MediaQuery.sizeOf(context).width / _designWidth;
    final paddingBottom = MediaQuery.paddingOf(context).bottom;

    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Column(
          children: [
            const SizedBox(height: 16),
            _buildPickupBar(scaleW),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
                child: _buildDrebaContent(),
              ),
            ),
            _buildReserveButton(scaleW, paddingBottom),
          ],
        ),
      ),
    );
  }

  /// Barre d'adresse (header) identique à l'ancienne page
  Widget _buildPickupBar(double scaleW) {
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: 16 * scaleW),
      child: Material(
        elevation: 8,
        shadowColor: Colors.black.withOpacity(0.15),
        borderRadius: BorderRadius.circular(16),
        color: Colors.white,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: _kOrange.withOpacity(0.15),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(Icons.trip_origin, color: _kOrange, size: 22),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextField(
                      controller: _pickupController,
                      onTap: () {
                        if (mounted) {
                          setState(() {
                            _showPickupSuggestions = _pickupSuggestions.isNotEmpty;
                          });
                        }
                      },
                      onChanged: (v) {
                        _searchPickup(v);
                      },
                      decoration: InputDecoration(
                        hintText: 'Adresse de départ ou Ma position',
                        isDense: true,
                        border: InputBorder.none,
                        contentPadding: EdgeInsets.zero,
                        hintStyle: GoogleFonts.poppins(fontSize: 15, color: AppTheme.grey500),
                      ),
                      style: GoogleFonts.poppins(fontSize: 15),
                    ),
                  ),
                  TextButton(
                    onPressed: _isMyPositionLoading
                        ? null
                        : () {
                            HapticFeedbackHelper.light();
                            _useMyPositionAsPickup();
                          },
                    child: _isMyPositionLoading
                        ? SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: _kOrange,
                            ),
                          )
                        : Text(
                            'Ma position',
                            style: GoogleFonts.poppins(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: _kOrange,
                            ),
                          ),
                  ),
                ],
              ),
            ),
            if (_showPickupSuggestions) 
              _isSearching 
                ? Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: const BorderRadius.vertical(bottom: Radius.circular(16)),
                      border: Border(top: BorderSide(color: AppTheme.grey200)),
                    ),
                    child: const Center(
                      child: Padding(
                        padding: EdgeInsets.all(8.0),
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    ),
                  )
                : _pickupSuggestions.isNotEmpty 
                  ? _buildSuggestionsList()
                  : Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(16)),
                        border: Border(top: BorderSide(color: AppTheme.grey200)),
                      ),
                      child: Text(
                        'Aucun résultat trouvé',
                        style: GoogleFonts.poppins(
                          fontSize: 14,
                          color: AppTheme.grey500,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ),
          ],
        ),
      ),
    );
  }

  Widget _buildSuggestionsList() {
    return Container(
      constraints: const BoxConstraints(maxHeight: 200),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(16)),
        border: Border(top: BorderSide(color: AppTheme.grey200)),
      ),
      child: ListView.builder(
        shrinkWrap: true,
        itemCount: _pickupSuggestions.length,
        itemBuilder: (_, i) {
          final s = _pickupSuggestions[i];
          return ListTile(
            dense: true,
            leading: const Icon(Icons.place, size: 20, color: AppTheme.grey600),
            title: Text(
              s.address,
              style: GoogleFonts.poppins(fontSize: 14),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            onTap: () {
              HapticFeedbackHelper.selection();
              _selectPickupSuggestion(s);
            },
          );
        },
      ),
    );
  }

  /// Contenu expérience client DREBA : textes, icônes, style Uber version DREBA
  Widget _buildDrebaContent() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 8),
        Text(
          'Bienvenue sur DREBA',
          style: GoogleFonts.poppins(
            fontSize: 26,
            fontWeight: FontWeight.w800,
            color: AppTheme.primaryBlack,
            letterSpacing: -0.5,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'Votre course en un tap. Simple, rapide, fiable.',
          style: GoogleFonts.poppins(
            fontSize: 15,
            color: AppTheme.grey600,
            height: 1.35,
          ),
        ),
        const SizedBox(height: 32),
        _buildFeatureRow(
          icon: Icons.schedule_rounded,
          title: 'Disponible 24h/24',
          subtitle: 'Réservez quand vous voulez, partout à Niamey.',
        ),
        const SizedBox(height: 20),
        _buildFeatureRow(
          icon: Icons.local_taxi_rounded,
          title: 'Chauffeurs vérifiés',
          subtitle: 'Des professionnels formés et suivis par DREBA.',
        ),
        const SizedBox(height: 20),
        _buildFeatureRow(
          icon: Icons.payments_rounded,
          title: 'Paiement flexible',
          subtitle: 'Espèces, portefeuille, NITA ou AMANA.',
        ),
        const SizedBox(height: 20),
        _buildFeatureRow(
          icon: Icons.verified_user_rounded,
          title: 'Prix transparent',
          subtitle: 'Estimation avant de réserver, sans mauvaise surprise.',
        ),
        const SizedBox(height: 28),
        Center(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
            decoration: BoxDecoration(
              color: _kOrange.withOpacity(0.1),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: _kOrange.withOpacity(0.4)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.star_rounded, color: _kOrange, size: 28),
                const SizedBox(width: 10),
                Text(
                  'L\'expérience VTC façon DREBA',
                  style: GoogleFonts.poppins(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.primaryBlack,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 24),
      ],
    );
  }

  Widget _buildFeatureRow({
    required IconData icon,
    required String title,
    required String subtitle,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            color: _kOrange.withOpacity(0.12),
            borderRadius: BorderRadius.circular(14),
          ),
          alignment: Alignment.center,
          child: Icon(icon, color: _kOrange, size: 26),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: GoogleFonts.poppins(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.primaryBlack,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                subtitle,
                style: GoogleFonts.poppins(
                  fontSize: 14,
                  color: AppTheme.grey600,
                  height: 1.35,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// Bouton Réserver une course (même style et redirection qu’avant)
  Widget _buildReserveButton(double scaleW, double paddingBottom) {
    return Padding(
      padding: EdgeInsets.fromLTRB(16 * scaleW, 16, 16 * scaleW, 24 + paddingBottom),
      child: Material(
        elevation: 6,
        shadowColor: Colors.black.withOpacity(0.12),
        borderRadius: BorderRadius.circular(16),
        color: Colors.transparent,
        child: InkWell(
          onTap: _isMyPositionLoading
              ? null
              : () {
                  HapticFeedbackHelper.medium();
                  _goToReservation();
                },
          borderRadius: BorderRadius.circular(16),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              color: Colors.black,
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.35),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.directions_car_rounded, color: Colors.white, size: 28),
                const SizedBox(width: 12),
                Text(
                  'Réserver une course',
                  style: GoogleFonts.poppins(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                    letterSpacing: 0.3,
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
