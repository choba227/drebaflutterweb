import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter_contacts/flutter_contacts.dart';
import 'package:geolocator/geolocator.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../../../../core/config/google_maps_config.dart';
import '../../../../core/constants/map_bounds.dart';
import '../../../../core/routing/route_observer.dart';
import '../../../../core/models/booking_model.dart';
import '../../../../core/services/address_search_service.dart';
import '../../../../core/services/firestore_service.dart';
import '../../../../core/services/location_service.dart';
import '../../../../core/services/pricing_service.dart';
import '../../../../core/services/route_service.dart';
import '../../../../core/services/session_service.dart';
import '../../../../core/services/saved_places_service.dart';
import '../../../../core/services/wallet_service.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/haptic_feedback_helper.dart';
import '../../../../core/utils/map_uber_style_helper.dart';
import '../../../../core/widgets/theme_shortcut_button.dart';
import '../../../../core/utils/responsive_helper.dart';

/// Flux de réservation style Uber :
/// étape 1 (carte + destination), étape 2 (profil course/paiement),
/// étape 3 (confirmation trajet), étape 4 (confirmation commande).
class ReservationUberFlowPage extends StatefulWidget {
  final SavedPlace? initialPlace;
  final bool asPickup;
  final bool embeddedInDashboard;

  /// Point de départ pré-rempli depuis l'accueil : { latitude, longitude, address }.
  final Map<String, dynamic>? initialPickup;

  /// Appelé au clic sur la cloche (notifications) dans l'AppBar quand embedded.
  final VoidCallback? onNotificationsPressed;

  /// Appelé au clic sur déconnexion dans l'AppBar quand embedded.
  final VoidCallback? onLogoutPressed;

  const ReservationUberFlowPage({
    super.key,
    this.initialPlace,
    this.asPickup = true,
    this.embeddedInDashboard = false,
    this.initialPickup,
    this.onNotificationsPressed,
    this.onLogoutPressed,
  });

  @override
  State<ReservationUberFlowPage> createState() =>
      _ReservationUberFlowPageState();
}

class _ReservationUberFlowPageState extends State<ReservationUberFlowPage>
    with RouteAware {
  static const bool _useReservationStep2Refonte = true;
  final _firestore = FirestoreService();
  final _destinationController = TextEditingController();
  final _pickupController = TextEditingController();
  final _destinationFocusNode = FocusNode();
  final _pickupFocusNode = FocusNode();

  static const LatLng _defaultMapCenter = LatLng(13.5127, 2.1124);

  int _step = 1;
  String? _clientPhone;

  /// ID client Firestore (uid pour Google/email, phone8 pour connexion téléphone).
  String? _clientId;
  String _clientName = '';

  /// Formulaire rétracté pour voir la carte ; réapparaît après 1 s une fois la destination connue (carte/pin).
  bool _formCollapsed = false;
  Timer? _formReappearTimer;

  // Étape 1 : carte + repère destination
  final Completer<GoogleMapController> _mapCompleter = Completer();
  LatLng _centerDestination = const LatLng(13.5127, 2.1124);
  String _destinationAddress = '';
  bool _isLoadingAddress = false;
  Timer? _geocodeDebounce;
  List<AddressSuggestion> _destinationSuggestions = [];
  bool _showDestinationSuggestions = false;

  // Étape 2 : départ / arrivée
  LatLng? _pickupLocation;
  LatLng? _destinationLocation;
  String _pickupAddress = '';
  List<AddressSuggestion> _pickupSuggestions = [];
  bool _showPickupSuggestions = false;
  bool _isMyPositionLoading = false;
  Timer? _pickupSearchDebounce;
  Timer? _destinationSearchDebounce;
  bool _isSearchingPickup = false;
  int _destinationSearchToken = 0;
  int _pickupSearchToken = 0;
  bool _isMyLocationLayerEnabled = false;

  /// True quand le départ vient du GPS (Ma position). Permet le raffinement automatique.
  bool _pickupFromMyPosition = false;
  double? _lastPickupAccuracy;
  Timer? _pickupRefinementTimer;
  static const int _maxPickupRefinements = 4;
  int _pickupRefinementCount = 0;
  static const double _goodAccuracyMeters = 10.0;
  String _rideFor = 'me';
  final _passengerNameController = TextEditingController();
  final _passengerPhoneController = TextEditingController();

  // Mode de course (étape 2)
  String _rideMode = 'normal'; // normal, solo
  int _seatsRequested = 1; // 1..4 (mode normal)
  static const int _maxSeatsNormal = 4;

  // Options et confirmation (étape 3)
  String _taxiCategory = 'simple'; // simple, standard, vip
  String _paymentMethod = 'wallet';
  String _paymentTiming = 'after';
  double? _estimatedPrice;
  double? _estimatedDistance;
  int? _estimatedDuration;
  double? _walletBalance;
  bool _isLoadingWalletBalance = false;
  bool _isSubmitting = false;
  bool _isCalculatingRoute = false;
  String? _estimationError;

  bool get _isSoloMode => _rideMode == 'solo';

  /// Médiane orange pickup → destination (étape 1)
  Set<Polyline> _routePolylines = {};
  Timer? _routeDebounce;
  LatLng? _cachedRoutePickup;
  LatLng? _cachedRouteDest;

  /// Mode économie : connexion faible → style léger + polyline fine (aucun impact sur précision).
  bool _isWeakConnection = false;
  StreamSubscription<List<ConnectivityResult>>? _connectivitySubscription;

  ModalRoute<void>? _currentRoute;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (route != null && route != _currentRoute) {
      if (_currentRoute != null) routeObserver.unsubscribe(this);
      _currentRoute = route;
      routeObserver.subscribe(this, route);
    }
  }

  @override
  void initState() {
    super.initState();
    MapUberStyleHelper.preload();
    WidgetsBinding.instance
        .addPostFrameCallback((_) => _loadSessionAndLocation());
    _applyInitialPlace();
    _applyInitialPickup();
    _initConnectivity();
  }

  Future<void> _initConnectivity() async {
    _updateConnectionState(await Connectivity().checkConnectivity());
    _connectivitySubscription =
        Connectivity().onConnectivityChanged.listen(_updateConnectionState);
  }

  void _updateConnectionState(List<ConnectivityResult> results) {
    // Faible = pas de connexion internet (none, ou aucun type utilisable).
    // WiFi, mobile, ethernet, VPN = connexion OK (pas faible).
    final hasUsableConnection = results.any((r) =>
        r == ConnectivityResult.wifi ||
        r == ConnectivityResult.mobile ||
        r == ConnectivityResult.ethernet ||
        r == ConnectivityResult.vpn);
    final weak = results.isEmpty || !hasUsableConnection;
    if (mounted && _isWeakConnection != weak) {
      setState(() {
        _isWeakConnection = weak;
        _cachedRoutePickup = null;
        _cachedRouteDest = null;
      });
      _scheduleRoutePolyline();
    }
  }

  bool get _isAddressFieldFocused =>
      _pickupFocusNode.hasFocus || _destinationFocusNode.hasFocus;

  LatLng _sanitizeCenter(LatLng point) {
    if (MapBounds.containsPosition(point)) return point;
    return _defaultMapCenter;
  }

  void _applyInitialPickup() {
    final pickup = widget.initialPickup;
    if (pickup == null) return;
    final lat = (pickup['latitude'] as num?)?.toDouble();
    final lng = (pickup['longitude'] as num?)?.toDouble();
    final address = (pickup['address'] as String?) ?? 'Ma position';
    if (lat != null && lng != null) {
      _pickupFromMyPosition = false;
      _pickupLocation = LatLng(lat, lng);
      _pickupAddress = address;
      _pickupController.text = address;
      setState(() {});
    }
  }

  void _applyInitialPlace() {
    final place = widget.initialPlace;
    if (place == null) return;
    final point = LatLng(place.latitude, place.longitude);
    if (widget.asPickup) {
      _pickupLocation = point;
      _pickupAddress = place.address;
      _pickupController.text = place.address;
    } else {
      _centerDestination = _sanitizeCenter(point);
      _destinationAddress = place.address;
      _destinationController.text = place.address;
      _destinationLocation = point;
    }
    setState(() {});
    _scheduleRoutePolyline();
  }

  Future<void> _loadSessionAndLocation() async {
    final phoneE164 = await SessionService.getClientPhoneE164();
    final clientId = await SessionService.getClientId();
    final name = await SessionService.getClientName();
    if (phoneE164 == null && clientId == null) {
      if (mounted) context.go('/client-login');
      return;
    }
    final phone8 = (phoneE164 ?? '+22700000000')
        .replaceAll('+227', '')
        .replaceAll(RegExp(r'\D'), '');
    final effectiveClientId = clientId ?? (phone8.length >= 8 ? phone8 : null);
    if (effectiveClientId == null || effectiveClientId.isEmpty) {
      if (mounted) context.go('/client-login');
      return;
    }

    Position? pos = await LocationService.getLastKnownPosition();
    if (pos == null) pos = await LocationService.getCurrentPosition();
    if (pos != null) {
      final pickup = LatLng(pos.latitude, pos.longitude);
      if (!mounted) return;
      final wasPickupNull = _pickupLocation == null;
      setState(() {
        _isMyLocationLayerEnabled = true;
        _clientPhone = phone8;
        _clientId = effectiveClientId;
        _clientName = name ?? '';
        if (_pickupLocation == null) {
          _pickupFromMyPosition = true;
          _pickupLocation = pickup;
          if (_pickupAddress.isEmpty) {
            _pickupAddress = 'Ma position';
            _pickupController.text = 'Ma position';
          }
        }
        if (_step == 1) {
          if (_destinationLocation != null) {
            _centerDestination = _sanitizeCenter(_destinationLocation!);
            _loadAddressForCenter();
          } else if (widget.initialPickup != null) {
            _centerDestination = _defaultMapCenter;
          } else {
            _centerDestination = _sanitizeCenter(_pickupLocation ?? pickup);
            _loadAddressForCenter();
          }
        }
      });
      if (wasPickupNull) _startPickupRefinement(pos.accuracy);
    } else {
      if (mounted) {
        setState(() {
          _clientPhone = phone8;
          _clientId = effectiveClientId;
          _clientName = name ?? '';
        });
      }
    }
    await _refreshWalletBalance(effectiveClientId);
  }

  Future<void> _refreshWalletBalance(String clientId) async {
    if (clientId.isEmpty || _isLoadingWalletBalance) return;
    if (mounted) {
      setState(() => _isLoadingWalletBalance = true);
    }
    try {
      final balance = await WalletService.getClientBalance(clientId);
      if (!mounted) return;
      setState(() => _walletBalance = balance);
    } catch (_) {
      // Le flux reste fonctionnel même si le solde n'est pas récupéré.
    } finally {
      if (mounted) {
        setState(() => _isLoadingWalletBalance = false);
      }
    }
  }

  String _walletBalanceLabel() {
    if (_isLoadingWalletBalance && _walletBalance == null) {
      return 'Solde: ...';
    }
    if (_walletBalance == null) {
      return 'Solde indisponible';
    }
    return 'Solde: ${_walletBalance!.toStringAsFixed(0)} FCFA';
  }

  bool _isWalletInsufficientForCurrentEstimate() {
    if (_walletBalance == null || _estimatedPrice == null) return false;
    return _walletBalance! < _estimatedPrice!;
  }

  String? _step2WalletWarningText() {
    if (_estimatedPrice == null || !_isWalletInsufficientForCurrentEstimate()) {
      return null;
    }
    return 'Solde insuffisant pour cette course (${_estimatedPrice!.toStringAsFixed(0)} FCFA).';
  }

  Future<void> _selectPaymentMethod(String value) async {
    final effectiveClientId = _clientId ?? _clientPhone;
    if (value == 'wallet' &&
        effectiveClientId != null &&
        effectiveClientId.isNotEmpty) {
      await _refreshWalletBalance(effectiveClientId);
    }
    if (!mounted) return;
    if (_paymentMethod != value) {
      setState(() => _paymentMethod = value);
    }
    if (value == 'wallet' &&
        _estimatedPrice != null &&
        _isWalletInsufficientForCurrentEstimate()) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Solde insuffisant. Rechargez votre portefeuille ou choisissez un autre mode de paiement.',
            style: GoogleFonts.poppins(),
          ),
          backgroundColor: AppTheme.errorRed,
        ),
      );
    }
  }

  String? _validatePassengerStep2Input() {
    if (_rideFor != 'other') return null;
    final name = _passengerNameController.text.trim();
    final digits =
        _passengerPhoneController.text.trim().replaceAll(RegExp(r'\D'), '');
    if (name.isEmpty) {
      return 'Renseignez le nom complet du passager.';
    }
    final isNigerLocal = digits.length == 8;
    final isNigerIntl = digits.startsWith('227') && digits.length == 11;
    if (!isNigerLocal && !isNigerIntl) {
      return 'Renseignez un numéro valide du passager (8 chiffres au Niger).';
    }
    return null;
  }

  String? _formatPassengerPhoneForBooking() {
    if (_rideFor != 'other') return null;
    final raw = _passengerPhoneController.text.trim();
    if (raw.isEmpty) return null;
    var digits = raw.replaceAll(RegExp(r'\D'), '');
    if (digits.startsWith('00227')) {
      digits = digits.substring(2); // 00227XXXXXXXX -> 227XXXXXXXX
    }
    if (digits.startsWith('227')) {
      return '+$digits';
    }
    if (digits.length == 8) {
      return '+227$digits';
    }
    return '+$digits';
  }

  @override
  void dispose() {
    if (_currentRoute != null) routeObserver.unsubscribe(this);
    _formReappearTimer?.cancel();
    _geocodeDebounce?.cancel();
    _pickupSearchDebounce?.cancel();
    _destinationSearchDebounce?.cancel();
    _routeDebounce?.cancel();
    _pickupRefinementTimer?.cancel();
    _connectivitySubscription?.cancel();
    _destinationFocusNode.dispose();
    _pickupFocusNode.dispose();
    _destinationController.dispose();
    _pickupController.dispose();
    _passengerNameController.dispose();
    _passengerPhoneController.dispose();
    super.dispose();
  }

  Future<void> _loadAddressForCenter() async {
    if (_isLoadingAddress) return;
    if (!mounted) return;
    setState(() => _isLoadingAddress = true);
    try {
      final address = await LocationService.getAddressFromCoordinates(
        _centerDestination.latitude,
        _centerDestination.longitude,
      );
      if (mounted) {
        final isEditingDestination = _destinationFocusNode.hasFocus;
        setState(() {
          if (!isEditingDestination) {
            _destinationAddress = address;
            _destinationController.text = address;
          }
          _destinationLocation = _centerDestination;
          _isLoadingAddress = false;
        });
        _scheduleRoutePolyline();
        if (_formCollapsed && !isEditingDestination) {
          _formReappearTimer?.cancel();
          _formReappearTimer = Timer(const Duration(seconds: 1), () {
            if (mounted && _formCollapsed) {
              setState(() => _formCollapsed = false);
            }
          });
        }
      }
    } catch (_) {
      if (mounted) {
        final isEditingDestination = _destinationFocusNode.hasFocus;
        setState(() {
          if (!isEditingDestination) {
            _destinationAddress = 'Adresse non trouvée';
            _destinationController.text = _destinationAddress;
          }
          _destinationLocation = _centerDestination;
          _isLoadingAddress = false;
        });
        _scheduleRoutePolyline();
      }
    }
  }

  void _scheduleRoutePolyline() {
    if (_step != 1) return;
    _routeDebounce?.cancel();
    _routeDebounce = Timer(const Duration(milliseconds: 400), () {
      _loadRoutePolyline();
    });
  }

  static bool _samePoint(LatLng a, LatLng b) {
    const e = 1e-6;
    return (a.latitude - b.latitude).abs() < e &&
        (a.longitude - b.longitude).abs() < e;
  }

  Future<void> _loadRoutePolyline() async {
    if (_pickupLocation == null || _destinationLocation == null) {
      if (mounted) {
        setState(() {
          _routePolylines = {};
          _cachedRoutePickup = null;
          _cachedRouteDest = null;
        });
      }
      return;
    }
    // En étapes 3/4, on conserve la dernière médiane calculée en étape 1
    // pour garder le tracé visible dans les écrans de confirmation.
    if (_step != 1) return;
    if (_cachedRoutePickup != null &&
        _cachedRouteDest != null &&
        _samePoint(_cachedRoutePickup!, _pickupLocation!) &&
        _samePoint(_cachedRouteDest!, _destinationLocation!)) {
      return;
    }
    try {
      final result = await RouteService.calculateRoute(
        startLat: _pickupLocation!.latitude,
        startLng: _pickupLocation!.longitude,
        endLat: _destinationLocation!.latitude,
        endLng: _destinationLocation!.longitude,
      );
      if (!mounted) return;
      final coords = result?['coordinates'] as List<dynamic>?;
      if (coords == null || coords.isEmpty) {
        if (mounted) {
          setState(() {
            _routePolylines = {};
            _cachedRoutePickup = null;
            _cachedRouteDest = null;
          });
        }
        return;
      }
      final points = coords
          .map(
              (c) => LatLng((c[0] as num).toDouble(), (c[1] as num).toDouble()))
          .toList();
      if (!mounted) return;
      setState(() {
        _routePolylines = {
          Polyline(
            polylineId: const PolylineId('pickup-destination'),
            points: points,
            width: _isWeakConnection ? 4 : 5,
            color: AppTheme.primaryOrange,
            geodesic: true,
          ),
        };
        _cachedRoutePickup = _pickupLocation;
        _cachedRouteDest = _destinationLocation;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _routePolylines = {};
          _cachedRoutePickup = null;
          _cachedRouteDest = null;
        });
      }
    }
  }

  /// Tap sur la carte : déplace le centre (pin orange) sur le point tapé, puis géocode.
  /// Améliore la précision sans toucher au pin ni aux marqueurs existants.
  void _onMapTap(LatLng position) {
    if (!MapBounds.containsPosition(position)) return;
    HapticFeedbackHelper.light();
    FocusScope.of(context).unfocus();
    _geocodeDebounce?.cancel();
    setState(() {
      _centerDestination = _sanitizeCenter(position);
      _destinationLocation = _centerDestination;
      _destinationSuggestions = [];
      _showDestinationSuggestions = false;
    });
    _moveMapTo(_centerDestination);
    _loadAddressForCenter();
  }

  LatLng? _lastCameraTarget;

  void _onCameraMove(CameraPosition position) {
    _lastCameraTarget = position.target;
    final keepExpanded = _isAddressFieldFocused ||
        _showPickupSuggestions ||
        _showDestinationSuggestions;
    if (!_formCollapsed && !keepExpanded) {
      _formReappearTimer?.cancel();
      setState(() => _formCollapsed = true);
    }
  }

  void _onCameraIdle() {
    if (_lastCameraTarget == null) return;
    if (!MapBounds.containsPosition(_lastCameraTarget!)) return;
    _geocodeDebounce?.cancel();
    _geocodeDebounce = Timer(const Duration(milliseconds: 120), () async {
      if (!mounted || _lastCameraTarget == null) return;
      final target = _lastCameraTarget!;
      setState(() {
        _centerDestination = target;
        _destinationLocation = target;
      });
      _loadAddressForCenter();
    });
  }

  void _onDestinationFieldTap() {
    if (!_destinationFocusNode.hasFocus) {
      _destinationFocusNode.requestFocus();
    }
    setState(() {
      _showDestinationSuggestions = true;
      _showPickupSuggestions = false;
      if (_formCollapsed) _formCollapsed = false;
    });
  }

  void _onPickupFieldTap() {
    if (!_pickupFocusNode.hasFocus) {
      _pickupFocusNode.requestFocus();
    }
    setState(() {
      _showPickupSuggestions = true;
      _showDestinationSuggestions = false;
      if (_formCollapsed) _formCollapsed = false;
    });
  }

  Future<void> _searchDestination(String query) async {
    _destinationSearchDebounce?.cancel();
    final trimmedQuery = query.trim();
    if (trimmedQuery.length < 2) {
      _destinationSearchToken++;
      setState(() {
        _destinationSuggestions = [];
      });
      return;
    }

    final token = ++_destinationSearchToken;
    _destinationSearchDebounce =
        Timer(const Duration(milliseconds: 250), () async {
      try {
        final list = await AddressSearchService.searchAddresses(trimmedQuery);
        if (!mounted || token != _destinationSearchToken) return;
        setState(() {
          _destinationSuggestions = list;
          _showDestinationSuggestions = true;
        });
      } catch (_) {
        if (!mounted || token != _destinationSearchToken) return;
        setState(() {
          _destinationSuggestions = [];
        });
      }
    });
  }

  Future<void> _searchPickup(String query) async {
    // Annuler la recherche précédente si elle existe
    _pickupSearchDebounce?.cancel();

    final trimmedQuery = query.trim();
    final lowerQuery = trimmedQuery.toLowerCase();

    // Si l'utilisateur écrit exactement "Ma position", déclencher la géolocalisation
    if (lowerQuery == 'ma position') {
      _pickupSearchToken++;
      if (mounted) {
        setState(() {
          _pickupSuggestions = [];
          _showPickupSuggestions = false;
          _isSearchingPickup = false;
        });
      }
      // Déclencher automatiquement la géolocalisation
      _useMyLocationForPickup();
      return;
    }

    // Ignorer les recherches pour les variantes partielles de "Ma position"
    if (lowerQuery.startsWith('ma positi') || trimmedQuery.length < 2) {
      _pickupSearchToken++;
      if (mounted) {
        setState(() {
          _pickupSuggestions = [];
          _showPickupSuggestions = false;
          _isSearchingPickup = false;
        });
      }
      return;
    }

    // Afficher l'état de recherche
    if (mounted) {
      setState(() {
        _isSearchingPickup = true;
        _showPickupSuggestions = true;
      });
    }

    // Debounce : attendre 300ms avant de rechercher pour éviter les recherches multiples
    final token = ++_pickupSearchToken;
    _pickupSearchDebounce = Timer(const Duration(milliseconds: 300), () async {
      if (!mounted) return;

      try {
        final list = await AddressSearchService.searchAddresses(trimmedQuery);
        if (mounted && token == _pickupSearchToken) {
          setState(() {
            _pickupSuggestions = list;
            _isSearchingPickup = false;
          });
        }
      } catch (_) {
        // Ignorer silencieusement les erreurs de recherche
        if (mounted && token == _pickupSearchToken) {
          setState(() {
            _pickupSuggestions = [];
            _isSearchingPickup = false;
          });
        }
      }
    });
  }

  void _selectDestinationSuggestion(AddressSuggestion s) {
    _destinationSearchToken++;
    _destinationSearchDebounce?.cancel();
    _geocodeDebounce?.cancel();
    HapticFeedbackHelper.light();
    setState(() {
      _destinationAddress = s.address;
      _destinationController.text = s.address;
      _destinationLocation = LatLng(s.latitude, s.longitude);
      _centerDestination = _sanitizeCenter(_destinationLocation!);
      _destinationSuggestions = [];
      _showDestinationSuggestions = false;
      if (_formCollapsed) _formCollapsed = false;
    });
    FocusScope.of(context).unfocus();
    _moveMapTo(_centerDestination);
    _scheduleRoutePolyline();
  }

  /// Géocode l'adresse tapée quand l'utilisateur valide (Entrée / Done / bouton)
  Future<void> _geocodeDestinationFromField() async {
    final txt = _destinationController.text.trim();
    if (txt.length < 2) return;
    if (_isLoadingAddress) return;
    if (!mounted) return;
    FocusScope.of(context).unfocus();
    setState(() => _isLoadingAddress = true);
    try {
      final pos = await LocationService.getCoordinatesFromAddress(
          '$txt, Niamey, Niger');
      if (pos != null &&
          mounted &&
          MapBounds.containsPosition(LatLng(pos.latitude, pos.longitude))) {
        final point = LatLng(pos.latitude, pos.longitude);
        HapticFeedbackHelper.light();
        setState(() {
          _destinationLocation = point;
          _centerDestination = _sanitizeCenter(point);
          _destinationAddress = txt;
          _destinationSuggestions = [];
          _showDestinationSuggestions = false;
          _isLoadingAddress = false;
        });
        _moveMapTo(_centerDestination);
        _scheduleRoutePolyline();
      } else if (mounted) {
        setState(() => _isLoadingAddress = false);
      }
    } catch (_) {
      if (mounted) setState(() => _isLoadingAddress = false);
    }
  }

  void _selectPickupSuggestion(AddressSuggestion s) {
    _pickupSearchToken++;
    _pickupSearchDebounce?.cancel();
    _stopPickupRefinement();
    setState(() {
      _pickupFromMyPosition = false;
      _pickupAddress = s.address;
      _pickupController.text = s.address;
      _pickupLocation = LatLng(s.latitude, s.longitude);
      _pickupSuggestions = [];
      _showPickupSuggestions = false;
    });
    FocusScope.of(context).unfocus();
    _scheduleRoutePolyline();
  }

  /// Aucun marqueur sur la carte : le pin de destination (style Uber) est l'overlay
  /// centré en haut de la carte — tête noire (light) / blanche (dark), précision intacte.
  Set<Marker> _buildStep1Markers() {
    return {};
  }

  Future<void> _moveMapTo(LatLng target) async {
    try {
      final ctrl = await _mapCompleter.future;
      await ctrl.animateCamera(
        CameraUpdate.newCameraPosition(
          CameraPosition(target: target, zoom: 17),
        ),
      );
    } catch (_) {}
  }

  @override
  void didPopNext() {
    if (!mounted) return;
    _restoreMapCamera();
  }

  /// Recentre la carte au retour d'une autre page (recharge, annulation, etc.)
  Future<void> _restoreMapCamera() async {
    if (_destinationLocation != null) {
      _moveMapTo(_destinationLocation!);
    } else if (_pickupLocation != null) {
      _moveMapTo(_pickupLocation!);
    }
  }

  void _stopPickupRefinement() {
    _pickupRefinementTimer?.cancel();
    _pickupRefinementTimer = null;
  }

  /// Rafraîchit la position de départ en arrière-plan tant que le client choisit la destination.
  void _startPickupRefinement(double initialAccuracy) {
    _stopPickupRefinement();
    _lastPickupAccuracy = initialAccuracy;
    _pickupRefinementCount = 0;
    if (initialAccuracy <= _goodAccuracyMeters) return;
    void scheduleNext() {
      if (!mounted ||
          !_pickupFromMyPosition ||
          _step != 1 ||
          _pickupRefinementCount >= _maxPickupRefinements ||
          (_lastPickupAccuracy ?? 999) <= _goodAccuracyMeters) {
        _stopPickupRefinement();
        return;
      }
      _pickupRefinementTimer = Timer(const Duration(seconds: 5), () async {
        if (!mounted) return;
        final shouldContinue = await _refinePickupLocation();
        if (mounted && shouldContinue) scheduleNext();
      });
    }

    scheduleNext();
  }

  /// Retourne true si on doit continuer le raffinement.
  Future<bool> _refinePickupLocation() async {
    if (!_pickupFromMyPosition ||
        _step != 1 ||
        _pickupRefinementCount >= _maxPickupRefinements) {
      return false;
    }
    _pickupRefinementCount++;
    try {
      final pos = await LocationService.getCurrentPosition();
      if (pos == null || !mounted)
        return _pickupRefinementCount < _maxPickupRefinements;
      final acc = pos.accuracy;
      if (acc > (_lastPickupAccuracy ?? double.infinity)) {
        return _pickupRefinementCount < _maxPickupRefinements;
      }
      _lastPickupAccuracy = acc;
      final latLng = LatLng(pos.latitude, pos.longitude);
      String addr = _pickupAddress;
      try {
        addr = await LocationService.getAddressFromCoordinates(
          pos.latitude,
          pos.longitude,
        );
      } catch (_) {}
      if (!mounted || !_pickupFromMyPosition) return false;
      setState(() {
        _pickupLocation = latLng;
        _pickupAddress = addr;
        _pickupController.text = addr;
      });
      _scheduleRoutePolyline();
      return acc > _goodAccuracyMeters &&
          _pickupRefinementCount < _maxPickupRefinements;
    } catch (_) {
      return _pickupRefinementCount < _maxPickupRefinements;
    }
  }

  Future<void> _useMyLocationForPickup() async {
    if (_isMyPositionLoading) return;
    setState(() => _isMyPositionLoading = true);
    try {
      final pos = await LocationService.getCurrentPosition();
      if (pos == null || !mounted) {
        if (mounted) {
          setState(() => _isMyPositionLoading = false);
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content:
                  Text('Impossible d\'obtenir la position. Vérifiez le GPS.'),
              backgroundColor: AppTheme.errorRed,
            ),
          );
        }
        return;
      }
      final latLng = LatLng(pos.latitude, pos.longitude);
      String addr = 'Ma position';
      try {
        addr = await LocationService.getAddressFromCoordinates(
          pos.latitude,
          pos.longitude,
        );
      } catch (_) {}
      if (!mounted) return;
      setState(() {
        _isMyLocationLayerEnabled = true;
        _pickupFromMyPosition = true;
        _pickupLocation = latLng;
        _pickupAddress = addr;
        _pickupController.text = addr;
        _showPickupSuggestions = false;
        _isMyPositionLoading = false;
      });
      _scheduleRoutePolyline();
      _startPickupRefinement(pos.accuracy);
    } catch (_) {
      if (mounted) {
        setState(() => _isMyPositionLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Erreur de localisation. Réessayez.'),
            backgroundColor: AppTheme.errorRed,
          ),
        );
      }
    }
  }

  Future<void> _goToStep2() async {
    await _resolveTypedAddressesBeforeStep2();
    if (!mounted) return;

    if (_pickupLocation == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Point de départ introuvable. Sélectionnez une suggestion ou utilisez Ma position.',
          ),
          backgroundColor: AppTheme.errorRed,
        ),
      );
      return;
    }
    if (_destinationLocation == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Destination introuvable. Choisissez une suggestion ou placez le repère sur la carte.',
          ),
          backgroundColor: AppTheme.errorRed,
        ),
      );
      return;
    }
    _stopPickupRefinement();
    setState(() {
      _showDestinationSuggestions = false;
      _showPickupSuggestions = false;
      _isCalculatingRoute = true;
      _estimationError = null;
    });
    try {
      await _calculateRouteAndPrice();
    } finally {
      if (mounted) {
        setState(() {
          _isCalculatingRoute = false;
          _step = 2;
        });
      }
    }
  }

  /// Résout automatiquement les adresses tapées avant de passer à l'étape 2.
  /// Cela évite les blocages quand l'utilisateur a saisi un texte sans valider
  /// explicitement une suggestion.
  Future<void> _resolveTypedAddressesBeforeStep2() async {
    final pickupText = _pickupController.text.trim();
    final destinationText = _destinationController.text.trim();
    final shouldResolvePickup =
        _pickupLocation == null && pickupText.length >= 2;
    final shouldResolveDestination =
        _destinationLocation == null && destinationText.length >= 2;

    if (!shouldResolvePickup && !shouldResolveDestination) return;
    if (_isLoadingAddress) return;
    if (!mounted) return;

    setState(() => _isLoadingAddress = true);
    LatLng? resolvedPickup;
    LatLng? resolvedDestination;

    try {
      if (shouldResolvePickup) {
        final pos = await LocationService.getCoordinatesFromAddress(
          '$pickupText, Niamey, Niger',
        );
        if (pos != null) {
          final point = LatLng(pos.latitude, pos.longitude);
          if (MapBounds.containsPosition(point)) {
            resolvedPickup = point;
          }
        }
      }

      if (shouldResolveDestination) {
        final pos = await LocationService.getCoordinatesFromAddress(
          '$destinationText, Niamey, Niger',
        );
        if (pos != null) {
          final point = LatLng(pos.latitude, pos.longitude);
          if (MapBounds.containsPosition(point)) {
            resolvedDestination = point;
          }
        }
      }
    } finally {
      if (mounted) {
        setState(() {
          if (resolvedPickup != null) {
            _pickupFromMyPosition = false;
            _pickupLocation = resolvedPickup;
            _pickupAddress = pickupText;
            _pickupController.text = pickupText;
            _showPickupSuggestions = false;
          }

          if (resolvedDestination != null) {
            _destinationLocation = resolvedDestination;
            _destinationAddress = destinationText;
            _destinationController.text = destinationText;
            _centerDestination = _sanitizeCenter(resolvedDestination);
            _destinationSuggestions = [];
            _showDestinationSuggestions = false;
          }

          _isLoadingAddress = false;
        });

        if (resolvedDestination != null) {
          _moveMapTo(_centerDestination);
        }
        if (resolvedPickup != null || resolvedDestination != null) {
          _scheduleRoutePolyline();
        }
      }
    }
  }

  Future<void> _goToStep3() async {
    final passengerError = _validatePassengerStep2Input();
    if (passengerError != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(passengerError),
          backgroundColor: AppTheme.errorRed,
        ),
      );
      return;
    }
    setState(() {
      _isCalculatingRoute = true;
      _estimationError = null;
    });
    try {
      await _calculateRouteAndPrice();
    } finally {
      if (mounted) {
        setState(() {
          _isCalculatingRoute = false;
          _step = 3;
        });
      }
    }
  }

  Future<void> _goToStep4() async {
    setState(() {
      _isCalculatingRoute = true;
      _estimationError = null;
    });
    try {
      await _calculateRouteAndPrice();
    } finally {
      if (mounted) {
        setState(() {
          _isCalculatingRoute = false;
          _step = 4;
        });
      }
    }
  }

  Future<void> _setRideMode(String mode) async {
    if (_rideMode == mode) return;
    setState(() {
      _rideMode = mode;
      if (_rideMode == 'solo') {
        _seatsRequested = 1;
      }
    });
    await _calculateRouteAndPrice();
  }

  Future<void> _calculateRouteAndPrice() async {
    if (_pickupLocation == null || _destinationLocation == null) return;
    final startLat = _pickupLocation!.latitude;
    final startLng = _pickupLocation!.longitude;
    final endLat = _destinationLocation!.latitude;
    final endLng = _destinationLocation!.longitude;

    double distanceMeters = 0;
    double durationSec = 0;

    final result = await RouteService.calculateRoute(
      startLat: startLat,
      startLng: startLng,
      endLat: endLat,
      endLng: endLng,
    );

    if (result != null) {
      distanceMeters = (result['distance'] as num?)?.toDouble() ?? 0.0;
      durationSec = (result['duration'] as num?)?.toDouble() ?? 0.0;
    } else {
      // Fallback : distance Haversine + estimation durée (~25 km/h en ville)
      distanceMeters = RouteService.calculateDistance(
        startLat,
        startLng,
        endLat,
        endLng,
      );
      durationSec = (distanceMeters / 1000) / 25 * 3600; // heures -> secondes
    }

    final distanceKm = distanceMeters / 1000;
    final durationMinutes = (durationSec / 60).ceil().clamp(1, 999);

    try {
      final priceResult = await PricingService.calculatePrice(
        distanceKm: distanceKm,
        durationMinutes: durationMinutes,
        serviceCategory: _taxiCategory,
        rideMode: _rideMode,
        isAirportTrip: PricingService.isAirportRideFromAddresses(
          pickupAddress: _pickupAddress,
          destinationAddress: _destinationAddress,
        ),
      );
      if (mounted) {
        setState(() {
          _estimatedPrice = priceResult.finalPrice;
          _estimatedDistance = distanceKm;
          _estimatedDuration = durationMinutes;
          _estimationError = null;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _estimationError = 'Impossible de calculer le prix';
          _estimatedDistance = distanceKm;
          _estimatedDuration = durationMinutes;
        });
      }
    }
  }

  Future<void> _submitBooking() async {
    final effectiveClientId = _clientId ?? _clientPhone;
    if (effectiveClientId == null ||
        _pickupLocation == null ||
        _destinationLocation == null) return;
    if (_paymentMethod == 'wallet') {
      final balance = await WalletService.getClientBalance(effectiveClientId);
      if (WalletService.isServiceBlockedByDebt(balance) && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Les services Dréba vous sont refusés jusqu\'au paiement de votre solde (${balance.toStringAsFixed(0)} FCFA). Rechargez votre portefeuille.',
            ),
            backgroundColor: AppTheme.errorRed,
          ),
        );
        return;
      }
      final price = _estimatedPrice ?? 0.0;
      if (balance < price) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'Solde insuffisant. Vous avez ${balance.toStringAsFixed(0)} FCFA.',
              ),
              backgroundColor: AppTheme.errorRed,
            ),
          );
        }
        return;
      }
    }
    final active = await _firestore.getActiveClientBooking(effectiveClientId);
    if (active != null && active.bookingId != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Vous avez déjà une course en cours.'),
          backgroundColor: AppTheme.primaryOrange,
        ),
      );
      return;
    }

    setState(() => _isSubmitting = true);
    Map<String, dynamic>? clientLocationMap;
    try {
      final pos = await LocationService.getCurrentPosition();
      if (pos != null) {
        clientLocationMap = {
          'latitude': pos.latitude,
          'longitude': pos.longitude,
          'lat': pos.latitude,
          'lng': pos.longitude,
        };
      }
    } catch (_) {}

    final draftBooking = Booking(
      status: 'pending',
      pickupAddress: _pickupController.text.trim().isEmpty
          ? _pickupAddress
          : _pickupController.text.trim(),
      pickupLocation: {
        'lat': _pickupLocation!.latitude,
        'lng': _pickupLocation!.longitude,
        'latitude': _pickupLocation!.latitude,
        'longitude': _pickupLocation!.longitude,
      },
      destinationAddress: _destinationController.text.trim().isEmpty
          ? _destinationAddress
          : _destinationController.text.trim(),
      destinationLocation: {
        'latitude': _destinationLocation!.latitude,
        'longitude': _destinationLocation!.longitude,
      },
      clientId: effectiveClientId,
      clientName: _clientName.isNotEmpty ? _clientName : null,
      clientPhone: '+227$_clientPhone',
      clientLocation: clientLocationMap,
      serviceType: _taxiCategory == 'simple'
          ? 'SIMPLE'
          : _taxiCategory == 'standard'
              ? 'STANDARD'
              : 'VIP',
      taxiCategory: _taxiCategory,
      rideMode: _rideMode,
      seatsRequested: _isSoloMode ? 1 : _seatsRequested,
      paymentMethod: _paymentMethod,
      paymentTiming: _paymentTiming,
      estimatedPrice: _estimatedPrice,
      estimatedDistance: _estimatedDistance,
      estimatedDuration: _estimatedDuration,
      payerName: _clientName.isNotEmpty ? _clientName : null,
      payerPhone: '+227$_clientPhone',
      isPaidForSomeoneElse: _rideFor == 'other',
      passengerName:
          _rideFor == 'other' && _passengerNameController.text.trim().isNotEmpty
              ? _passengerNameController.text.trim()
              : null,
      passengerPhone: _formatPassengerPhoneForBooking(),
    );

    if (!mounted) return;
    setState(() => _isSubmitting = false);
    // Passer le draft à BookingPublicationPage (batch matching intelligent)
    context.push('/driver-selection', extra: draftBooking);
  }

  @override
  Widget build(BuildContext context) {
    final showBackButton = !widget.embeddedInDashboard || _step > 1;

    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final appBarBg =
        theme.appBarTheme.backgroundColor ?? theme.scaffoldBackgroundColor;
    final appBarFg = theme.appBarTheme.iconTheme?.color ??
        (isDark ? AppTheme.darkAccentYellow : AppTheme.primaryBlack);
    final titleColor = theme.appBarTheme.titleTextStyle?.color ??
        (isDark ? Colors.white : AppTheme.primaryBlack);

    return Scaffold(
      resizeToAvoidBottomInset: true,
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: appBarBg,
        elevation: 0,
        automaticallyImplyLeading: false,
        leading: showBackButton
            ? IconButton(
                icon: Icon(Icons.arrow_back, color: appBarFg),
                onPressed: () {
                  HapticFeedbackHelper.light();
                  if (_step > 1) {
                    setState(() => _step--);
                  } else if (!widget.embeddedInDashboard) {
                    FocusScope.of(context).unfocus();
                    if (mounted) context.pop();
                  }
                },
              )
            : null,
        title: Text(
          _step == 1
              ? 'Où allez-vous ?'
              : _step == 2
                  ? (_useReservationStep2Refonte
                      ? 'Ir ma koy no?'
                      : 'Choix du mode')
                  : _step == 3
                      ? 'Confirmation du trajet'
                      : (_useReservationStep2Refonte
                          ? 'Confirmation de commande'
                          : 'Options et confirmation'),
          style: GoogleFonts.poppins(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: titleColor,
          ),
        ),
        actions: [
          if (_step == 1) ...[
            const ThemeShortcutButton(),
            IconButton(
              icon: Icon(Icons.notifications_outlined, color: appBarFg),
              onPressed: () {
                HapticFeedbackHelper.light();
                if (widget.onNotificationsPressed != null) {
                  widget.onNotificationsPressed!();
                }
              },
            ),
          ],
        ],
      ),
      body: _step == 1
          ? _buildStep1()
          : _step == 2
              ? (_useReservationStep2Refonte
                  ? _buildStep2Refonte()
                  : _buildStep2RideMode())
              : _step == 3
                  ? (_useReservationStep2Refonte
                      ? _buildStep3RouteConfirmation()
                      : _buildStep3())
                  : _buildStep4FinalConfirmation(),
    );
  }

  Widget _buildStep1() {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final sheetBg = isDark ? AppTheme.darkSurfaceContainer : Colors.white;
    final cardBg = isDark ? AppTheme.darkCard : Colors.white;

    return Stack(
      fit: StackFit.expand,
      children: [
        ClipRect(
          child: GoogleMap(
            key: const ValueKey('reservation_map_step1'),
            initialCameraPosition: CameraPosition(
              target: _centerDestination,
              zoom: 13.0, // Zoom initial réduit pour voir plus de zone
            ),
            markers: _buildStep1Markers(),
            polylines: _routePolylines,
            minMaxZoomPreference: const MinMaxZoomPreference(10, 19),
            cameraTargetBounds: CameraTargetBounds(MapBounds.niamey),
            myLocationEnabled: _isMyLocationLayerEnabled,
            myLocationButtonEnabled: false,
            zoomControlsEnabled: false,
            zoomGesturesEnabled: true,
            scrollGesturesEnabled: true,
            tiltGesturesEnabled: true,
            rotateGesturesEnabled: true,
            mapType: MapType.normal,
            mapToolbarEnabled: false,
            style: isDark
                ? GoogleMapsConfig.mapStyleDark
                : (_isWeakConnection ? GoogleMapsConfig.mapStyleEconomy : null),
            onMapCreated: (ctrl) {
              if (!_mapCompleter.isCompleted) _mapCompleter.complete(ctrl);
            },
            onTap: _onMapTap,
            onCameraMove: _onCameraMove,
            onCameraIdle: _onCameraIdle,
          ),
        ),
        Positioned(
          right: 12,
          bottom: MediaQuery.of(context).size.height * 0.35,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Material(
                elevation: 2,
                borderRadius: BorderRadius.circular(8),
                color: cardBg,
                child: InkWell(
                  onTap: () async {
                    HapticFeedbackHelper.light();
                    final ctrl = await _mapCompleter.future;
                    ctrl.animateCamera(CameraUpdate.zoomIn());
                  },
                  borderRadius: BorderRadius.circular(8),
                  child: SizedBox(
                    width: 36,
                    height: 36,
                    child: Icon(Icons.add,
                        color: theme.colorScheme.onSurface, size: 22),
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Material(
                elevation: 2,
                borderRadius: BorderRadius.circular(8),
                color: cardBg,
                child: InkWell(
                  onTap: () async {
                    HapticFeedbackHelper.light();
                    final ctrl = await _mapCompleter.future;
                    ctrl.animateCamera(CameraUpdate.zoomOut());
                  },
                  borderRadius: BorderRadius.circular(8),
                  child: SizedBox(
                    width: 36,
                    height: 36,
                    child: Icon(Icons.remove,
                        color: Theme.of(context).colorScheme.onSurface,
                        size: 22),
                  ),
                ),
              ),
            ],
          ),
        ),
        // Pin destination style Uber : tête noire (light) / blanche (dark), pointe au centre
        Align(
          alignment: Alignment.center,
          child: IgnorePointer(
            child: Transform.translate(
              offset: const Offset(0, -29),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      color: theme.colorScheme.onSurface,
                      border: Border.all(color: sheetBg, width: 2),
                      shape: BoxShape.circle,
                    ),
                  ),
                  Container(
                    width: 3,
                    height: 20,
                    color: AppTheme.primaryOrange,
                  ),
                  Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      color: AppTheme.accentGold,
                      shape: BoxShape.circle,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: Material(
            color: Colors.transparent,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.of(context).size.height * 0.55,
              ),
              child: AnimatedSize(
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeOutCubic,
                alignment: Alignment.bottomCenter,
                child: Container(
                  decoration: BoxDecoration(
                    color: sheetBg,
                    borderRadius:
                        const BorderRadius.vertical(top: Radius.circular(20)),
                    boxShadow: isDark
                        ? null
                        : [
                            BoxShadow(
                              color: Colors.black.withOpacity(0.08),
                              blurRadius: 16,
                              offset: const Offset(0, -4),
                            ),
                          ],
                  ),
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 280),
                    switchInCurve: Curves.easeOutCubic,
                    switchOutCurve: Curves.easeInCubic,
                    child: _formCollapsed
                        ? KeyedSubtree(
                            key: const ValueKey('collapsed'),
                            child: _buildCollapsedForm())
                        : KeyedSubtree(
                            key: const ValueKey('expanded'),
                            child: _buildExpandedForm()),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildCollapsedForm() {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final secondaryColor =
        isDark ? AppTheme.darkTextSecondary : AppTheme.grey600;

    final hp = ResponsiveHelper.horizontalPadding(context);
    final vp = ResponsiveHelper.verticalPadding(context);
    final bodySize = ResponsiveHelper.bodyFontSize(context);
    final iconSize = ResponsiveHelper.iconSize(context);
    final br = ResponsiveHelper.borderRadius(context);
    final dest = _destinationAddress.isNotEmpty
        ? _destinationAddress
        : (_destinationLocation != null
            ? 'Choisir sur la carte'
            : 'Où allez-vous ?');
    return InkWell(
      onTap: () {
        HapticFeedbackHelper.light();
        setState(() => _formCollapsed = false);
      },
      borderRadius: BorderRadius.vertical(top: Radius.circular(br * 1.25)),
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          hp,
          vp,
          hp,
          MediaQuery.of(context).padding.bottom + vp,
        ),
        child: Row(
          children: [
            Icon(Icons.place_rounded,
                color: AppTheme.accentGold, size: iconSize),
            SizedBox(width: ResponsiveHelper.spacing(context)),
            Expanded(
              child: Text(
                dest,
                style: GoogleFonts.poppins(
                  fontSize: bodySize + 1,
                  fontWeight: FontWeight.w500,
                  color: theme.colorScheme.onSurface,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            Icon(Icons.keyboard_arrow_up_rounded,
                color: secondaryColor, size: iconSize + 4),
          ],
        ),
      ),
    );
  }

  Widget _buildExpandedForm() {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cardBg = isDark ? AppTheme.darkCard : Colors.white;
    final borderColor = isDark ? AppTheme.darkBorder : AppTheme.grey200;
    final secondaryColor =
        isDark ? AppTheme.darkTextSecondary : AppTheme.grey600;
    final tertiaryColor = isDark ? AppTheme.darkTextTertiary : AppTheme.grey500;

    final hp = ResponsiveHelper.horizontalPadding(context);
    final vp = ResponsiveHelper.verticalPadding(context);
    final sp = ResponsiveHelper.spacing(context);
    final titleSize = ResponsiveHelper.subtitleFontSize(context);
    final bodySize = ResponsiveHelper.bodyFontSize(context);
    final br = ResponsiveHelper.borderRadius(context);
    final iconSize = ResponsiveHelper.iconSize(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(
        hp,
        vp,
        hp,
        MediaQuery.of(context).padding.bottom + vp * 1.5,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Départ et destination',
                      style: GoogleFonts.poppins(
                        fontSize: titleSize,
                        fontWeight: FontWeight.w700,
                        color: Theme.of(context).colorScheme.onSurface,
                      ),
                    ),
                    SizedBox(height: sp * 0.25),
                    Text(
                      'Saisissez les adresses ou déplacez le repère sur la carte',
                      style: GoogleFonts.poppins(
                        fontSize: bodySize,
                        color: secondaryColor,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                icon: Icon(Icons.keyboard_arrow_down_rounded,
                    color: secondaryColor, size: iconSize + 4),
                onPressed: () {
                  HapticFeedbackHelper.light();
                  _formReappearTimer?.cancel();
                  setState(() => _formCollapsed = true);
                },
              ),
            ],
          ),
          SizedBox(height: sp),
          Container(
            decoration: BoxDecoration(
              color: cardBg,
              borderRadius: BorderRadius.circular(br),
              border: Border.all(color: borderColor),
              boxShadow: isDark
                  ? null
                  : [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.04),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ],
            ),
            child: Column(
              children: [
                Padding(
                  padding: EdgeInsets.fromLTRB(hp, 4, hp * 0.5, 4),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      SizedBox(
                        width: iconSize + 2,
                        child: Center(
                          child: Container(
                            width: 10,
                            height: 10,
                            decoration: BoxDecoration(
                              color: AppTheme.primaryOrange,
                              shape: BoxShape.circle,
                              boxShadow: [
                                BoxShadow(
                                  color:
                                      AppTheme.primaryOrange.withOpacity(0.3),
                                  blurRadius: 4,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      SizedBox(width: sp),
                      Expanded(
                        child: TextField(
                          controller: _pickupController,
                          focusNode: _pickupFocusNode,
                          onTap: _onPickupFieldTap,
                          onChanged: (v) => _searchPickup(v),
                          decoration: InputDecoration(
                            hintText: 'Point de départ',
                            isDense: true,
                            border: InputBorder.none,
                            contentPadding: EdgeInsets.symmetric(
                              horizontal: 0,
                              vertical: vp,
                            ),
                            hintStyle: GoogleFonts.poppins(
                              fontSize: bodySize + 1,
                              color: tertiaryColor,
                            ),
                          ),
                          style: GoogleFonts.poppins(
                            fontSize: bodySize + 1,
                            fontWeight: FontWeight.w500,
                            color: theme.colorScheme.onSurface,
                          ),
                        ),
                      ),
                      TextButton(
                        style: TextButton.styleFrom(
                          padding: EdgeInsets.symmetric(
                              horizontal: sp, vertical: sp * 0.5),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        onPressed: _isMyPositionLoading
                            ? null
                            : _useMyLocationForPickup,
                        child: _isMyPositionLoading
                            ? SizedBox(
                                width: iconSize,
                                height: iconSize,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: AppTheme.primaryOrange,
                                ),
                              )
                            : Text(
                                'Ma position',
                                style: GoogleFonts.poppins(
                                  fontSize: bodySize,
                                  fontWeight: FontWeight.w600,
                                  color: AppTheme.primaryOrange,
                                ),
                              ),
                      ),
                    ],
                  ),
                ),
                Divider(
                  height: 1,
                  thickness: 1,
                  indent: iconSize + 2 + sp + 8,
                  endIndent: hp,
                  color: borderColor,
                ),
                Padding(
                  padding: EdgeInsets.fromLTRB(hp, 4, hp, 4),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      SizedBox(
                        width: iconSize + 2,
                        child: Center(
                          child: Icon(
                            Icons.place_rounded,
                            size: iconSize,
                            color: AppTheme.accentGold,
                          ),
                        ),
                      ),
                      SizedBox(width: sp),
                      Expanded(
                        child: TextField(
                          controller: _destinationController,
                          focusNode: _destinationFocusNode,
                          textInputAction: TextInputAction.done,
                          onTap: _onDestinationFieldTap,
                          onChanged: (v) {
                            if (v != _destinationAddress) _searchDestination(v);
                          },
                          onSubmitted: (_) {
                            FocusScope.of(context).unfocus();
                            _geocodeDestinationFromField();
                          },
                          onEditingComplete: () =>
                              _geocodeDestinationFromField(),
                          decoration: InputDecoration(
                            hintText: 'Où allez-vous ?',
                            isDense: true,
                            border: InputBorder.none,
                            contentPadding: EdgeInsets.symmetric(
                              horizontal: 0,
                              vertical: vp,
                            ),
                            hintStyle: GoogleFonts.poppins(
                              fontSize: bodySize + 1,
                              color: tertiaryColor,
                            ),
                          ),
                          style: GoogleFonts.poppins(
                            fontSize: bodySize + 1,
                            fontWeight: FontWeight.w500,
                            color: theme.colorScheme.onSurface,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (_showPickupSuggestions)
            Container(
              margin: const EdgeInsets.only(top: 8),
              constraints: const BoxConstraints(maxHeight: 160),
              decoration: BoxDecoration(
                color: cardBg,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: borderColor),
              ),
              child: _isSearchingPickup
                  ? Padding(
                      padding: const EdgeInsets.all(16),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: AppTheme.primaryOrange,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Text(
                            'Recherche...',
                            style: GoogleFonts.poppins(
                              fontSize: 14,
                              color: secondaryColor,
                            ),
                          ),
                        ],
                      ),
                    )
                  : _pickupSuggestions.isEmpty
                      ? Padding(
                          padding: const EdgeInsets.all(16),
                          child: Text(
                            'Aucun résultat',
                            style: GoogleFonts.poppins(
                              fontSize: 14,
                              color: tertiaryColor,
                            ),
                          ),
                        )
                      : ListView.builder(
                          shrinkWrap: true,
                          itemCount: _pickupSuggestions.length,
                          itemBuilder: (_, i) {
                            final s = _pickupSuggestions[i];
                            return ListTile(
                              dense: true,
                              leading: Icon(Icons.place,
                                  size: 20, color: secondaryColor),
                              title: Text(
                                s.address,
                                style: GoogleFonts.poppins(
                                    fontSize: 14,
                                    color: theme.colorScheme.onSurface),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                              onTap: () => _selectPickupSuggestion(s),
                            );
                          },
                        ),
            ),
          if (_isLoadingAddress)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Row(
                children: [
                  SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: AppTheme.accentGold,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'Chargement de l\'adresse...',
                    style: GoogleFonts.poppins(
                      fontSize: 12,
                      color: secondaryColor,
                    ),
                  ),
                ],
              ),
            ),
          if (_showDestinationSuggestions && _destinationSuggestions.isNotEmpty)
            Container(
              margin: const EdgeInsets.only(top: 8),
              constraints: const BoxConstraints(maxHeight: 200),
              decoration: BoxDecoration(
                color: cardBg,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: borderColor),
              ),
              child: ListView.builder(
                shrinkWrap: true,
                itemCount: _destinationSuggestions.length,
                itemBuilder: (_, i) {
                  final s = _destinationSuggestions[i];
                  return ListTile(
                    dense: true,
                    leading: Icon(Icons.place, size: 20, color: secondaryColor),
                    title: Text(
                      s.address,
                      style: GoogleFonts.poppins(
                          fontSize: 14, color: theme.colorScheme.onSurface),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    onTap: () => _selectDestinationSuggestion(s),
                  );
                },
              ),
            ),
          SizedBox(height: sp),
          SizedBox(
            height: ResponsiveHelper.primaryButtonHeight(context),
            width: double.infinity,
            child: ElevatedButton(
              onPressed: (_isLoadingAddress || _isCalculatingRoute)
                  ? null
                  : () {
                      HapticFeedbackHelper.medium();
                      _goToStep2();
                    },
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.primaryOrange,
                foregroundColor: Colors.white,
                padding: EdgeInsets.symmetric(horizontal: hp, vertical: vp),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(br),
                ),
              ),
              child: _isCalculatingRoute
                  ? Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SizedBox(
                          width: iconSize,
                          height: iconSize,
                          child: const CircularProgressIndicator(
                            strokeWidth: 2,
                            valueColor:
                                AlwaysStoppedAnimation<Color>(Colors.white),
                          ),
                        ),
                        SizedBox(width: sp),
                        Text(
                          'Calcul du trajet...',
                          style: GoogleFonts.poppins(
                            fontSize: bodySize + 2,
                            fontWeight: FontWeight.w600,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    )
                  : Text(
                      'Voir l\'estimation',
                      style: GoogleFonts.poppins(
                        fontSize: bodySize + 2,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStep2Refonte() {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final hp = ResponsiveHelper.horizontalPadding(context);
    final vp = ResponsiveHelper.verticalPadding(context);
    final sp = ResponsiveHelper.spacing(context);
    final mediaQuery = MediaQuery.of(context);
    final safeBottom = mediaQuery.padding.bottom;
    final keyboardInset = mediaQuery.viewInsets.bottom;
    final bottomNavOffset = widget.embeddedInDashboard
        ? ResponsiveHelper.bottomNavHeight(context) +
            ResponsiveHelper.bottomNavPadding(context).vertical +
            sp
        : 0.0;
    final surfaceBg = isDark ? AppTheme.darkScaffold : const Color(0xFFF8F7F5);
    final cardBg = isDark ? AppTheme.darkCard : Colors.white;
    final borderColor = isDark ? AppTheme.darkBorder : AppTheme.grey200;
    final sectionTitleColor = theme.colorScheme.onSurface;
    final subtitleColor =
        isDark ? AppTheme.darkTextSecondary : AppTheme.grey500;
    final activeBg = isDark ? AppTheme.darkCard : Colors.white;
    final segmentedBg = isDark
        ? AppTheme.darkSurfaceContainer
        : AppTheme.grey200.withOpacity(0.5);
    final labelColor = isDark ? AppTheme.darkTextSecondary : AppTheme.grey700;
    final secondaryColor =
        isDark ? AppTheme.darkTextSecondary : AppTheme.grey600;
    final tertiaryColor = isDark ? AppTheme.darkTextTertiary : AppTheme.grey500;
    final bottomPadding = safeBottom + keyboardInset + bottomNavOffset + 92;

    return Container(
      color: surfaceBg,
      child: SafeArea(
        top: false,
        child: Stack(
          children: [
            SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(hp, vp, hp, bottomPadding),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(height: sp * 0.3),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: const [
                      _RefonteStepDot(active: false, width: 8),
                      SizedBox(width: 10),
                      _RefonteStepDot(active: false, width: 8),
                      SizedBox(width: 10),
                      _RefonteStepDot(active: true, width: 24),
                    ],
                  ),
                  SizedBox(height: sp * 1.4),
                  Text(
                    'Pour qui ?',
                    style: GoogleFonts.poppins(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: sectionTitleColor,
                    ),
                  ),
                  SizedBox(height: sp * 0.8),
                  Container(
                    decoration: BoxDecoration(
                      color: segmentedBg,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    padding: const EdgeInsets.all(4),
                    child: Row(
                      children: [
                        Expanded(
                          child: InkWell(
                            borderRadius: BorderRadius.circular(10),
                            onTap: () => setState(() => _rideFor = 'me'),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 180),
                              height: 40,
                              decoration: BoxDecoration(
                                color: _rideFor == 'me'
                                    ? activeBg
                                    : Colors.transparent,
                                borderRadius: BorderRadius.circular(10),
                                boxShadow: _rideFor == 'me' && !isDark
                                    ? [
                                        BoxShadow(
                                          color: Colors.black.withOpacity(0.05),
                                          blurRadius: 6,
                                          offset: const Offset(0, 2),
                                        ),
                                      ]
                                    : null,
                              ),
                              alignment: Alignment.center,
                              child: Text(
                                'Moi',
                                style: GoogleFonts.poppins(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color: _rideFor == 'me'
                                      ? sectionTitleColor
                                      : subtitleColor,
                                ),
                              ),
                            ),
                          ),
                        ),
                        Expanded(
                          child: InkWell(
                            borderRadius: BorderRadius.circular(10),
                            onTap: () => setState(() => _rideFor = 'other'),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 180),
                              height: 40,
                              decoration: BoxDecoration(
                                color: _rideFor == 'other'
                                    ? activeBg
                                    : Colors.transparent,
                                borderRadius: BorderRadius.circular(10),
                                boxShadow: _rideFor == 'other' && !isDark
                                    ? [
                                        BoxShadow(
                                          color: Colors.black.withOpacity(0.05),
                                          blurRadius: 6,
                                          offset: const Offset(0, 2),
                                        ),
                                      ]
                                    : null,
                              ),
                              alignment: Alignment.center,
                              child: Text(
                                'Quelqu\'un d\'autre',
                                style: GoogleFonts.poppins(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color: _rideFor == 'other'
                                      ? sectionTitleColor
                                      : subtitleColor,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  SizedBox(height: sp * 1.4),
                  if (_rideFor == 'other') ...[
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: cardBg,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: AppTheme.primaryOrange.withOpacity(0.28),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Informations du passager',
                            style: GoogleFonts.poppins(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: sectionTitleColor,
                            ),
                          ),
                          SizedBox(height: sp * 0.7),
                          OutlinedButton.icon(
                            onPressed: _pickPassengerFromContacts,
                            icon: const Icon(Icons.contacts_outlined, size: 20),
                            label: const Text('Choisir dans mes contacts'),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppTheme.primaryOrange,
                              side: const BorderSide(
                                  color: AppTheme.primaryOrange),
                            ),
                          ),
                          SizedBox(height: sp * 0.7),
                          TextField(
                            controller: _passengerNameController,
                            decoration: InputDecoration(
                              labelText: 'Nom complet du passager',
                              hintText: 'Ex: Amadou Diallo',
                              fillColor: cardBg,
                              filled: true,
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10),
                                borderSide: BorderSide(color: borderColor),
                              ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10),
                                borderSide: BorderSide(color: borderColor),
                              ),
                              labelStyle:
                                  GoogleFonts.poppins(color: labelColor),
                              hintStyle:
                                  GoogleFonts.poppins(color: tertiaryColor),
                              prefixIcon: Icon(Icons.person_outline,
                                  color: secondaryColor),
                            ),
                            style: GoogleFonts.poppins(
                                color: theme.colorScheme.onSurface),
                            textCapitalization: TextCapitalization.words,
                          ),
                          SizedBox(height: sp * 0.7),
                          TextField(
                            controller: _passengerPhoneController,
                            decoration: InputDecoration(
                              labelText: 'Téléphone du passager',
                              hintText: 'Ex: 90123456 ou +22790123456',
                              fillColor: cardBg,
                              filled: true,
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10),
                                borderSide: BorderSide(color: borderColor),
                              ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10),
                                borderSide: BorderSide(color: borderColor),
                              ),
                              labelStyle:
                                  GoogleFonts.poppins(color: labelColor),
                              hintStyle:
                                  GoogleFonts.poppins(color: tertiaryColor),
                              prefixIcon: Icon(Icons.phone_outlined,
                                  color: secondaryColor),
                            ),
                            style: GoogleFonts.poppins(
                                color: theme.colorScheme.onSurface),
                            keyboardType: TextInputType.phone,
                          ),
                        ],
                      ),
                    ),
                    SizedBox(height: sp * 1.4),
                  ],
                  Text(
                    'Catégorie de chauffeur',
                    style: GoogleFonts.poppins(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: sectionTitleColor,
                    ),
                  ),
                  SizedBox(height: sp * 0.8),
                  Row(
                    children: [
                      Expanded(
                        child: _buildStep2RefonteCategoryCard(
                          value: 'simple',
                          iconPath: 'assets/icons/SIMPLE.png',
                          label: 'Simple',
                          description: 'Économique',
                          selected: _taxiCategory == 'simple',
                          cardBg: cardBg,
                          accentColor: labelColor,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _buildStep2RefonteCategoryCard(
                          value: 'standard',
                          iconPath: 'assets/icons/STANDARD.png',
                          label: 'Standard',
                          description: 'Confort',
                          selected: _taxiCategory == 'standard',
                          cardBg: cardBg,
                          accentColor: AppTheme.primaryOrange,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _buildStep2RefonteCategoryCard(
                          value: 'vip',
                          iconPath: 'assets/icons/VIP.png',
                          label: 'VIP',
                          description: 'Premium',
                          selected: _taxiCategory == 'vip',
                          cardBg: cardBg,
                          accentColor: AppTheme.accentGold,
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: sp * 1.4),
                  Text(
                    'Mode de paiement',
                    style: GoogleFonts.poppins(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: sectionTitleColor,
                    ),
                  ),
                  SizedBox(height: sp * 0.8),
                  _buildStep2RefontePaymentTile(
                    value: 'wallet',
                    title: 'Portefeuille',
                    subtitle: _walletBalanceLabel(),
                    icon: Icons.account_balance_wallet,
                    selected: _paymentMethod == 'wallet',
                    cardBg: cardBg,
                    borderColor: borderColor,
                    warningText: _step2WalletWarningText(),
                  ),
                  SizedBox(height: sp * 0.6),
                  _buildStep2RefontePaymentTile(
                    value: 'cash',
                    title: 'Espèces',
                    icon: Icons.payments,
                    selected: _paymentMethod == 'cash',
                    cardBg: cardBg,
                    borderColor: borderColor,
                  ),
                  SizedBox(height: sp * 0.6),
                  _buildStep2RefontePaymentTile(
                    value: 'nita',
                    title: 'NITA Transfert',
                    icon: Icons.account_balance,
                    selected: _paymentMethod == 'nita',
                    cardBg: cardBg,
                    borderColor: borderColor,
                  ),
                  SizedBox(height: sp * 0.6),
                  _buildStep2RefontePaymentTile(
                    value: 'amana',
                    title: 'AMANA Transfert',
                    icon: Icons.send_to_mobile,
                    selected: _paymentMethod == 'amana',
                    cardBg: cardBg,
                    borderColor: borderColor,
                  ),
                ],
              ),
            ),
            Align(
              alignment: Alignment.bottomCenter,
              child: Container(
                padding: EdgeInsets.fromLTRB(hp, 10, hp, safeBottom + 10),
                decoration: BoxDecoration(
                  color: surfaceBg.withOpacity(0.88),
                  border: Border(
                    top: BorderSide(
                      color: borderColor.withOpacity(0.6),
                      width: 1,
                    ),
                  ),
                ),
                child: SizedBox(
                  height: 56,
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: (_isSubmitting || _estimatedPrice == null)
                        ? null
                        : () {
                            HapticFeedbackHelper.medium();
                            _goToStep3();
                          },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.primaryOrange,
                      foregroundColor: AppTheme.primaryBlack,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      elevation: 3,
                    ),
                    child: _isSubmitting
                        ? const SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                'Continuer',
                                style: GoogleFonts.poppins(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(width: 8),
                              const Icon(Icons.local_taxi),
                            ],
                          ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStep2RefonteCategoryCard({
    required String value,
    required String iconPath,
    required String label,
    required String description,
    required bool selected,
    required Color cardBg,
    required Color accentColor,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final passiveBorderColor = isDark ? AppTheme.darkBorder : AppTheme.grey200;
    final passiveTextColor =
        isDark ? AppTheme.darkTextSecondary : AppTheme.grey700;
    final passiveSubtextColor =
        isDark ? AppTheme.darkTextTertiary : AppTheme.grey500;
    return InkWell(
      onTap: () async {
        if (_taxiCategory == value) return;
        HapticFeedbackHelper.selection();
        setState(() => _taxiCategory = value);
        await _calculateRouteAndPrice();
      },
      borderRadius: BorderRadius.circular(12),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 6),
        decoration: BoxDecoration(
          color: selected ? accentColor.withOpacity(0.12) : cardBg,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected ? accentColor : passiveBorderColor,
            width: selected ? 2 : 1,
          ),
          boxShadow: selected
              ? [
                  BoxShadow(
                    color: accentColor.withOpacity(0.20),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  )
                ]
              : null,
        ),
        child: Column(
          children: [
            SizedBox(
              width: 42,
              height: 42,
              child: Image.asset(
                iconPath,
                fit: BoxFit.contain,
                errorBuilder: (_, __, ___) => Icon(
                  Icons.directions_car,
                  color: accentColor,
                  size: 30,
                ),
              ),
            ),
            const SizedBox(height: 7),
            Text(
              label,
              style: GoogleFonts.poppins(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: selected ? accentColor : passiveTextColor,
              ),
            ),
            Text(
              description,
              style: GoogleFonts.poppins(
                fontSize: 10,
                fontWeight: FontWeight.w500,
                color: passiveSubtextColor,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStep2RefontePaymentTile({
    required String value,
    required String title,
    String? subtitle,
    required IconData icon,
    required bool selected,
    required Color cardBg,
    required Color borderColor,
    String? warningText,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => _selectPaymentMethod(value),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: cardBg,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected
                ? AppTheme.primaryOrange.withOpacity(0.7)
                : borderColor,
          ),
          boxShadow: selected
              ? [
                  BoxShadow(
                    color: AppTheme.primaryOrange.withOpacity(0.14),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ]
              : null,
        ),
        child: Row(
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              width: 22,
              height: 22,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: selected ? AppTheme.primaryOrange : AppTheme.grey400,
                  width: 2,
                ),
                color:
                    selected ? AppTheme.primaryOrange.withOpacity(0.15) : null,
              ),
              child: selected
                  ? const Icon(
                      Icons.check,
                      size: 14,
                      color: AppTheme.primaryOrange,
                    )
                  : null,
            ),
            const SizedBox(width: 10),
            Icon(icon, color: AppTheme.grey600),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: GoogleFonts.poppins(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (subtitle != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: GoogleFonts.poppins(
                        fontSize: 12,
                        color: AppTheme.grey500,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                  if (warningText != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      warningText,
                      style: GoogleFonts.poppins(
                        fontSize: 12,
                        color: AppTheme.errorRed,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStep3RouteConfirmation() {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final hp = ResponsiveHelper.horizontalPadding(context);
    final vp = ResponsiveHelper.verticalPadding(context);
    final sp = ResponsiveHelper.spacing(context);
    final safeBottom = MediaQuery.of(context).padding.bottom;
    final bottomNavOffset = widget.embeddedInDashboard
        ? ResponsiveHelper.bottomNavHeight(context) +
            ResponsiveHelper.bottomNavPadding(context).vertical
        : 0.0;
    final panelBg = isDark ? AppTheme.darkSurface : Colors.white;
    final panelBorder = isDark ? AppTheme.darkBorder : AppTheme.grey200;
    final subtitleColor =
        isDark ? AppTheme.darkTextSecondary : AppTheme.grey600;

    return Column(
      children: [
        SizedBox(
          height: MediaQuery.of(context).size.height * 0.42,
          child: _buildSharedTripMap(),
        ),
        Expanded(
          child: Container(
            width: double.infinity,
            decoration: BoxDecoration(
              color: panelBg,
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(24)),
              border: Border(top: BorderSide(color: panelBorder)),
              boxShadow: isDark
                  ? null
                  : [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.08),
                        blurRadius: 16,
                        offset: const Offset(0, -4),
                      )
                    ],
            ),
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(
                  hp, vp, hp, safeBottom + bottomNavOffset + vp),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 44,
                      height: 4,
                      decoration: BoxDecoration(
                        color: panelBorder,
                        borderRadius: BorderRadius.circular(999),
                      ),
                    ),
                  ),
                  SizedBox(height: sp),
                  Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: isDark
                          ? AppTheme.darkSurfaceContainer
                          : AppTheme.grey100,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: _step3ModeChip(
                            label: 'Mode Normal (Partagé)',
                            selected: _rideMode == 'normal',
                            onTap: () => _setRideMode('normal'),
                          ),
                        ),
                        Expanded(
                          child: _step3ModeChip(
                            label: 'Mode Seul (Privé)',
                            selected: _rideMode == 'solo',
                            onTap: () => _setRideMode('solo'),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (!_isSoloMode) ...[
                    SizedBox(height: sp * 1.2),
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: AppTheme.primaryOrange.withOpacity(0.1),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(
                            Icons.group,
                            color: AppTheme.primaryOrange,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Nombre de places',
                                style: GoogleFonts.poppins(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  color: theme.colorScheme.onSurface,
                                ),
                              ),
                              Text(
                                'Max $_maxSeatsNormal passagers',
                                style: GoogleFonts.poppins(
                                  fontSize: 12,
                                  color: subtitleColor,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 6),
                          decoration: BoxDecoration(
                            color: isDark
                                ? AppTheme.darkSurfaceContainer
                                : AppTheme.grey50,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: panelBorder),
                          ),
                          child: Row(
                            children: [
                              _seatAdjustButton(
                                icon: Icons.remove,
                                onTap: _seatsRequested > 1
                                    ? () async {
                                        setState(() => _seatsRequested--);
                                        await _calculateRouteAndPrice();
                                      }
                                    : null,
                              ),
                              SizedBox(width: sp),
                              Text(
                                '$_seatsRequested',
                                style: GoogleFonts.poppins(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              SizedBox(width: sp),
                              _seatAdjustButton(
                                icon: Icons.add,
                                onTap: _seatsRequested < _maxSeatsNormal
                                    ? () async {
                                        setState(() => _seatsRequested++);
                                        await _calculateRouteAndPrice();
                                      }
                                    : null,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    SizedBox(height: sp),
                    _buildStep3PassengerBubbles(),
                  ],
                  SizedBox(height: sp * 1.2),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: isDark
                          ? AppTheme.darkSurfaceContainer
                          : AppTheme.grey50,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: panelBorder),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(Icons.schedule,
                                    size: 16, color: subtitleColor),
                                const SizedBox(width: 4),
                                Text(
                                  _estimatedDuration != null
                                      ? '$_estimatedDuration min'
                                      : '--',
                                  style: GoogleFonts.poppins(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: subtitleColor,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Icon(Icons.straighten,
                                    size: 16, color: subtitleColor),
                                const SizedBox(width: 4),
                                Text(
                                  _estimatedDistance != null
                                      ? '${_estimatedDistance!.toStringAsFixed(1)} km'
                                      : '--',
                                  style: GoogleFonts.poppins(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: subtitleColor,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'Estimation du prix',
                              style: GoogleFonts.poppins(
                                fontSize: 11,
                                color: subtitleColor,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              _estimatedPrice != null
                                  ? '${_estimatedPrice!.toStringAsFixed(0)} FCFA'
                                  : (_estimationError ?? '--'),
                              style: GoogleFonts.poppins(
                                fontSize: 28,
                                fontWeight: FontWeight.w800,
                                color: theme.colorScheme.onSurface,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  SizedBox(height: sp * 1.5),
                  SizedBox(
                    height: 54,
                    child: ElevatedButton(
                      onPressed:
                          (_isCalculatingRoute || _estimatedPrice == null)
                              ? null
                              : () {
                                  HapticFeedbackHelper.medium();
                                  _goToStep4();
                                },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.primaryOrange,
                        foregroundColor: AppTheme.primaryBlack,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: _isCalculatingRoute
                          ? const SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Text(
                              'Confirmer la réservation',
                              style: GoogleFonts.poppins(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildStep4FinalConfirmation() {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final hp = ResponsiveHelper.horizontalPadding(context);
    final vp = ResponsiveHelper.verticalPadding(context);
    final sp = ResponsiveHelper.spacing(context);
    final safeBottom = MediaQuery.of(context).padding.bottom;
    final bottomNavOffset = widget.embeddedInDashboard
        ? ResponsiveHelper.bottomNavHeight(context) +
            ResponsiveHelper.bottomNavPadding(context).vertical
        : 0.0;
    final cardBg = isDark ? AppTheme.darkCard : Colors.white;
    final borderColor = isDark ? AppTheme.darkBorder : AppTheme.grey200;
    final mutedColor = isDark ? AppTheme.darkTextSecondary : AppTheme.grey600;
    final pickupText = _pickupController.text.trim().isEmpty
        ? _pickupAddress
        : _pickupController.text.trim();
    final destinationText = _destinationController.text.trim().isEmpty
        ? _destinationAddress
        : _destinationController.text.trim();

    return SafeArea(
      top: false,
      child: Column(
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(hp, vp, hp, sp),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: SizedBox(
                height: 165,
                child: _buildSharedTripMap(),
              ),
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(
                  hp, 0, hp, safeBottom + bottomNavOffset + vp),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _step4RouteTile(
                    markerLabel: 'A',
                    markerColor: const Color(0xFF34C759),
                    title: 'Départ',
                    value: pickupText.isEmpty ? 'Non défini' : pickupText,
                    borderColor: borderColor,
                    cardBg: cardBg,
                  ),
                  SizedBox(height: sp * 0.8),
                  _step4RouteTile(
                    markerLabel: 'B',
                    markerColor: const Color(0xFFFF3B30),
                    title: 'Destination',
                    value: destinationText.isEmpty
                        ? 'Non définie'
                        : destinationText,
                    borderColor: borderColor,
                    cardBg: cardBg,
                  ),
                  SizedBox(height: sp),
                  Text(
                    'Détails du trajet',
                    style: GoogleFonts.poppins(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: mutedColor,
                    ),
                  ),
                  SizedBox(height: sp * 0.7),
                  Row(
                    children: [
                      Expanded(
                        child: _step4DetailCard(
                          icon: Icons.person,
                          label: 'Mode',
                          value: _isSoloMode ? 'Seul' : 'Normal',
                          cardBg: cardBg,
                          borderColor: borderColor,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _step4DetailCard(
                          icon: Icons.directions_car,
                          label: 'Catégorie',
                          value: _taxiCategory.toUpperCase(),
                          cardBg: cardBg,
                          borderColor: borderColor,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _step4DetailCard(
                          icon: Icons.group,
                          label: 'Passagers',
                          value: '${_isSoloMode ? 1 : _seatsRequested} Siège',
                          cardBg: cardBg,
                          borderColor: borderColor,
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: sp),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: cardBg,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: borderColor),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: isDark
                                ? AppTheme.darkSurfaceContainer
                                : AppTheme.grey100,
                          ),
                          child: const Icon(Icons.person_outline),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Passager',
                                style: GoogleFonts.poppins(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              Text(
                                _rideFor == 'other'
                                    ? ((_passengerNameController.text
                                            .trim()
                                            .isEmpty
                                        ? 'Pour quelqu\'un d\'autre'
                                        : _passengerNameController.text.trim()))
                                    : 'Pour moi-même',
                                style: GoogleFonts.poppins(
                                  fontSize: 12,
                                  color: mutedColor,
                                ),
                              ),
                            ],
                          ),
                        ),
                        TextButton(
                          onPressed: () => setState(() => _step = 2),
                          child: const Text('Modifier'),
                        ),
                      ],
                    ),
                  ),
                  SizedBox(height: sp),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: cardBg,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: borderColor),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          _paymentMethod == 'wallet'
                              ? Icons.account_balance_wallet
                              : _paymentMethod == 'cash'
                                  ? Icons.payments
                                  : _paymentMethod == 'nita'
                                      ? Icons.account_balance
                                      : Icons.send_to_mobile,
                          color: AppTheme.primaryOrange,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Paiement',
                                style: GoogleFonts.poppins(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              Text(
                                _paymentMethod.toUpperCase(),
                                style: GoogleFonts.poppins(
                                  fontSize: 12,
                                  color: mutedColor,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              'Estimation',
                              style: GoogleFonts.poppins(
                                fontSize: 11,
                                color: mutedColor,
                              ),
                            ),
                            Text(
                              _estimatedPrice != null
                                  ? '${_estimatedPrice!.toStringAsFixed(0)} FCFA'
                                  : '--',
                              style: GoogleFonts.poppins(
                                fontSize: 20,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  SizedBox(height: sp * 1.2),
                  SizedBox(
                    height: 54,
                    child: ElevatedButton(
                      onPressed: (_isSubmitting || _estimatedPrice == null)
                          ? null
                          : () {
                              HapticFeedbackHelper.medium();
                              _submitBooking();
                            },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.primaryOrange,
                        foregroundColor: AppTheme.primaryBlack,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: _isSubmitting
                          ? const SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Text(
                              'Confirmer et chercher un chauffeur',
                              style: GoogleFonts.poppins(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton(
                    onPressed: () => setState(() => _step = 3),
                    child: const Text('Modifier les détails'),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSharedTripMap() {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return Stack(
      fit: StackFit.expand,
      children: [
        GoogleMap(
          key: const ValueKey('reservation_shared_map'),
          initialCameraPosition: CameraPosition(
            target: _destinationLocation ?? _centerDestination,
            zoom: 13.0,
          ),
          markers: _buildSharedTripMarkers(),
          polylines: _routePolylines,
          minMaxZoomPreference: const MinMaxZoomPreference(10, 19),
          cameraTargetBounds: CameraTargetBounds(MapBounds.niamey),
          myLocationEnabled: _isMyLocationLayerEnabled,
          myLocationButtonEnabled: false,
          zoomControlsEnabled: false,
          zoomGesturesEnabled: false,
          scrollGesturesEnabled: false,
          tiltGesturesEnabled: false,
          rotateGesturesEnabled: false,
          mapType: MapType.normal,
          mapToolbarEnabled: false,
          style: isDark
              ? GoogleMapsConfig.mapStyleDark
              : (_isWeakConnection ? GoogleMapsConfig.mapStyleEconomy : null),
          onMapCreated: (ctrl) async {
            if (!_mapCompleter.isCompleted) _mapCompleter.complete(ctrl);
            await _fitSharedMapToTrip(ctrl);
          },
        ),
      ],
    );
  }

  Future<void> _fitSharedMapToTrip(GoogleMapController controller) async {
    if (_pickupLocation == null || _destinationLocation == null) return;
    final pickup = _pickupLocation!;
    final destination = _destinationLocation!;
    if (_samePoint(pickup, destination)) {
      try {
        await controller.animateCamera(
          CameraUpdate.newCameraPosition(
            CameraPosition(target: destination, zoom: 16),
          ),
        );
      } catch (_) {}
      return;
    }
    final southLat = pickup.latitude < destination.latitude
        ? pickup.latitude
        : destination.latitude;
    final northLat = pickup.latitude > destination.latitude
        ? pickup.latitude
        : destination.latitude;
    final westLng = pickup.longitude < destination.longitude
        ? pickup.longitude
        : destination.longitude;
    final eastLng = pickup.longitude > destination.longitude
        ? pickup.longitude
        : destination.longitude;
    final bounds = LatLngBounds(
      southwest: LatLng(southLat, westLng),
      northeast: LatLng(northLat, eastLng),
    );
    try {
      await controller.animateCamera(
        CameraUpdate.newLatLngBounds(bounds, 68),
      );
    } catch (_) {
      try {
        await controller.animateCamera(
          CameraUpdate.newCameraPosition(
            CameraPosition(target: destination, zoom: 14),
          ),
        );
      } catch (_) {}
    }
  }

  Set<Marker> _buildSharedTripMarkers() {
    final markers = <Marker>{};
    if (_pickupLocation != null) {
      markers.add(MapUberStyleHelper.pickupMarker(
        id: const MarkerId('pickup_shared'),
        position: _pickupLocation!,
      ));
    }
    if (_destinationLocation != null) {
      markers.add(MapUberStyleHelper.destinationMarker(
        id: const MarkerId('destination_shared'),
        position: _destinationLocation!,
      ));
    }
    return markers;
  }

  Widget _step3ModeChip({
    required String label,
    required bool selected,
    required Future<void> Function() onTap,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return InkWell(
      onTap: () async {
        HapticFeedbackHelper.selection();
        await onTap();
      },
      borderRadius: BorderRadius.circular(10),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        height: 40,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected
              ? (isDark ? AppTheme.darkCard : Colors.white)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Text(
          label,
          textAlign: TextAlign.center,
          style: GoogleFonts.poppins(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: selected
                ? AppTheme.primaryOrange
                : (isDark ? AppTheme.darkTextSecondary : AppTheme.grey600),
          ),
        ),
      ),
    );
  }

  Widget _seatAdjustButton({
    required IconData icon,
    required Future<void> Function()? onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap == null
            ? null
            : () async {
                HapticFeedbackHelper.light();
                await onTap();
              },
        borderRadius: BorderRadius.circular(999),
        child: Container(
          width: 30,
          height: 30,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: onTap == null
                ? AppTheme.grey200
                : AppTheme.primaryOrange.withOpacity(0.15),
          ),
          child: Icon(icon, size: 16, color: AppTheme.primaryOrange),
        ),
      ),
    );
  }

  Widget _buildStep3PassengerBubbles() {
    final names = <String>[];
    if (_clientName.trim().isNotEmpty) names.add(_clientName.trim());
    if (_rideFor == 'other' &&
        _passengerNameController.text.trim().isNotEmpty) {
      names.add(_passengerNameController.text.trim());
    }
    final target = _seatsRequested.clamp(1, _maxSeatsNormal);
    while (names.length < target) {
      names.add('Passager ${names.length + 1}');
    }
    final onboard = names.take(target).toList();
    return Row(
      children: [
        Expanded(
          child: SizedBox(
            height: 32,
            child: Stack(
              children: [
                for (int i = 0; i < onboard.length && i < 4; i++)
                  Positioned(
                    left: i * 20,
                    child: CircleAvatar(
                      radius: 16,
                      backgroundColor: Colors.white,
                      child: CircleAvatar(
                        radius: 14,
                        backgroundColor:
                            AppTheme.primaryOrange.withOpacity(0.25),
                        child: Text(
                          onboard[i].trim().isNotEmpty
                              ? onboard[i].trim().substring(0, 1).toUpperCase()
                              : '?',
                          style: GoogleFonts.poppins(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.primaryBlack,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        Text(
          '${onboard.length} déjà à bord',
          style: GoogleFonts.poppins(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: AppTheme.grey500,
          ),
        ),
      ],
    );
  }

  Widget _step4RouteTile({
    required String markerLabel,
    required Color markerColor,
    required String title,
    required String value,
    required Color borderColor,
    required Color cardBg,
  }) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor),
      ),
      child: Row(
        children: [
          Container(
            width: 20,
            height: 20,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: markerColor,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: markerColor.withOpacity(0.28),
                  blurRadius: 6,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Text(
              markerLabel,
              style: GoogleFonts.poppins(
                fontSize: 10,
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: GoogleFonts.poppins(
                    fontSize: 11,
                    color: AppTheme.grey500,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  value,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.poppins(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _step4DetailCard({
    required IconData icon,
    required String label,
    required String value,
    required Color cardBg,
    required Color borderColor,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        children: [
          Icon(icon, color: AppTheme.primaryOrange, size: 20),
          const SizedBox(height: 4),
          Text(
            label,
            style: GoogleFonts.poppins(
              fontSize: 11,
              color: AppTheme.grey500,
              fontWeight: FontWeight.w600,
            ),
          ),
          Text(
            value,
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: GoogleFonts.poppins(
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStep2RideMode() {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final isVerySmall = ResponsiveHelper.isVerySmallScreen(context);
    final cardBg = isDark ? AppTheme.darkCard : Colors.white;
    final borderColor = isDark ? AppTheme.darkBorder : AppTheme.grey200;
    final secondaryColor =
        isDark ? AppTheme.darkTextSecondary : AppTheme.grey600;
    final hp = ResponsiveHelper.horizontalPadding(context);
    final vp = ResponsiveHelper.verticalPadding(context);
    final sp = ResponsiveHelper.spacing(context);
    final mediaQuery = MediaQuery.of(context);
    final bottomInset = mediaQuery.padding.bottom;
    final keyboardInset = mediaQuery.viewInsets.bottom;
    final dashboardBottomOffset = widget.embeddedInDashboard
        ? ResponsiveHelper.bottomNavHeight(context) +
            ResponsiveHelper.bottomNavPadding(context).vertical +
            sp
        : 0.0;

    return SafeArea(
      top: false,
      child: LayoutBuilder(
        builder: (context, constraints) {
          return SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
              hp,
              vp * 1.2,
              hp,
              bottomInset + keyboardInset + dashboardBottomOffset + vp * 1.2,
            ),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: constraints.maxHeight),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildStep2HeroCard(
                    isDark: isDark,
                    secondaryColor: secondaryColor,
                  ),
                  SizedBox(height: sp * 1.1),
                  _buildRideModeLargeCard(
                    mode: 'normal',
                    title: 'Mode normal',
                    subtitle: 'Car-sharing, jusqu’à 4 places',
                    details:
                        'Barème actuel appliqué • idéal pour trajet économique',
                    icon: Icons.groups_rounded,
                  ),
                  SizedBox(height: sp),
                  _buildRideModeLargeCard(
                    mode: 'solo',
                    title: 'Mode seul',
                    subtitle: 'Véhicule privatisé',
                    details: 'Prix normal x3 • Nuit 00h-05h +30%',
                    icon: Icons.person_pin_circle_outlined,
                  ),
                  if (!_isSoloMode) ...[
                    SizedBox(height: sp * 1.1),
                    _buildSeatSelectorCard(
                      compact: false,
                      title: 'Nombre de places',
                      subtitle: 'Vous pouvez réserver de 1 à 4 places.',
                    ),
                  ],
                  SizedBox(height: sp * 1.1),
                  _buildTripSummaryCard(),
                  SizedBox(height: sp),
                  Container(
                    padding: EdgeInsets.symmetric(
                        horizontal: 14, vertical: isVerySmall ? 12 : 14),
                    decoration: BoxDecoration(
                      color: cardBg,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: borderColor),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Estimation actuelle',
                          style: GoogleFonts.poppins(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: theme.colorScheme.onSurface,
                          ),
                        ),
                        Flexible(
                          child: Text(
                            _estimatedPrice != null
                                ? '${_estimatedPrice!.toStringAsFixed(0)} FCFA'
                                : (_estimationError ?? '—'),
                            textAlign: TextAlign.end,
                            style: GoogleFonts.poppins(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: _estimatedPrice != null
                                  ? AppTheme.primaryOrange
                                  : secondaryColor,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  SizedBox(height: sp * 1.1),
                  SizedBox(
                    height: ResponsiveHelper.primaryButtonHeight(context),
                    child: ElevatedButton(
                      onPressed: _isCalculatingRoute
                          ? null
                          : () {
                              HapticFeedbackHelper.medium();
                              _goToStep3();
                            },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.primaryOrange,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: _isCalculatingRoute
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                valueColor:
                                    AlwaysStoppedAnimation<Color>(Colors.white),
                              ),
                            )
                          : Text(
                              'Continuer vers la confirmation',
                              style: GoogleFonts.poppins(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildStep2HeroCard({
    required bool isDark,
    required Color secondaryColor,
  }) {
    final baseGradient = isDark
        ? const [Color(0xFF2D1B0E), Color(0xFF1C1712)]
        : const [Color(0xFFFFF4EA), Color(0xFFFFFAF4)];
    final iconBg = isDark
        ? AppTheme.primaryOrange.withOpacity(0.18)
        : AppTheme.primaryOrange.withOpacity(0.12);
    final titleColor = isDark ? Colors.white : AppTheme.primaryBlack;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: baseGradient,
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: AppTheme.primaryOrange.withOpacity(isDark ? 0.45 : 0.22),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: iconBg,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.tune_rounded,
                  color: AppTheme.primaryOrange,
                  size: 22,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Personnalisez votre trajet',
                      style: GoogleFonts.poppins(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: titleColor,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'Choisissez le mode idéal et ajustez vos places en quelques secondes.',
                      style: GoogleFonts.poppins(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w500,
                        color: secondaryColor,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _buildInfoBadge(
                icon: Icons.flag_outlined,
                label: 'Étape 2/3',
                isDark: isDark,
              ),
              _buildInfoBadge(
                icon: _isSoloMode
                    ? Icons.person_outline
                    : Icons.groups_2_outlined,
                label: _isSoloMode ? 'Mode seul' : 'Mode normal',
                isDark: isDark,
              ),
              if (!_isSoloMode)
                _buildInfoBadge(
                  icon: Icons.event_seat_outlined,
                  label: '$_seatsRequested place(s)',
                  isDark: isDark,
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildInfoBadge({
    required IconData icon,
    required String label,
    required bool isDark,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: isDark
            ? Colors.white.withOpacity(0.05)
            : AppTheme.primaryOrange.withOpacity(0.08),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: AppTheme.primaryOrange.withOpacity(isDark ? 0.4 : 0.2),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: AppTheme.primaryOrange),
          const SizedBox(width: 6),
          Text(
            label,
            style: GoogleFonts.poppins(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: isDark ? Colors.white : AppTheme.primaryBlack,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStep3() {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cardBg = isDark ? AppTheme.darkCard : Colors.white;
    final borderColor = isDark ? AppTheme.darkBorder : AppTheme.grey200;
    final labelColor = isDark ? AppTheme.darkTextSecondary : AppTheme.grey700;
    final secondaryColor =
        isDark ? AppTheme.darkTextSecondary : AppTheme.grey600;
    final tertiaryColor = isDark ? AppTheme.darkTextTertiary : AppTheme.grey500;
    final mediaQuery = MediaQuery.of(context);
    final hp = ResponsiveHelper.horizontalPadding(context);
    final vp = ResponsiveHelper.verticalPadding(context);
    final sp = ResponsiveHelper.spacing(context);
    final bottomInset = mediaQuery.padding.bottom;
    final keyboardInset = mediaQuery.viewInsets.bottom;
    final dashboardBottomOffset = widget.embeddedInDashboard
        ? ResponsiveHelper.bottomNavHeight(context) +
            ResponsiveHelper.bottomNavPadding(context).vertical +
            sp
        : 0.0;

    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          hp,
          vp * 1.2,
          hp,
          bottomInset + keyboardInset + dashboardBottomOffset + vp,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildStep3ModeShortcutCard(
              isDark: isDark,
              secondaryColor: secondaryColor,
            ),
            SizedBox(height: sp),
            const SizedBox(height: 12),
            Row(
              children: [
                _buildPill(
                  icon: Icons.person_outline,
                  label: _rideFor == 'me' ? 'Pour moi' : 'Pour quelqu\'un',
                  onTap: () {
                    setState(() {
                      _rideFor = _rideFor == 'me' ? 'other' : 'me';
                    });
                  },
                ),
              ],
            ),
            const SizedBox(height: 16),
            Text(
              'Type de chauffeur',
              style: GoogleFonts.poppins(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: Theme.of(context).colorScheme.onSurface,
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _buildTaxiCategoryCard(
                    category: 'simple',
                    iconPath: 'assets/icons/SIMPLE.png',
                    label: 'Simple',
                    desc: 'Économique',
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _buildTaxiCategoryCard(
                    category: 'standard',
                    iconPath: 'assets/icons/STANDARD.png',
                    label: 'Standard',
                    desc: 'Confort',
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _buildTaxiCategoryCard(
                    category: 'vip',
                    iconPath: 'assets/icons/VIP.png',
                    label: 'VIP',
                    desc: 'Premium',
                  ),
                ),
              ],
            ),
            if (_rideFor == 'other') ...[
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: cardBg,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                      color: AppTheme.primaryOrange.withOpacity(0.3)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Informations du passager',
                      style: GoogleFonts.poppins(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: Theme.of(context).colorScheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      onPressed: _pickPassengerFromContacts,
                      icon: const Icon(Icons.contacts_outlined, size: 20),
                      label: const Text('Choisir dans mes contacts'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppTheme.primaryOrange,
                        side: const BorderSide(color: AppTheme.primaryOrange),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _passengerNameController,
                      decoration: InputDecoration(
                        labelText: 'Nom complet du passager',
                        hintText: 'Ex: Amadou Diallo',
                        fillColor: cardBg,
                        filled: true,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                          borderSide: BorderSide(color: borderColor),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                          borderSide: BorderSide(color: borderColor),
                        ),
                        labelStyle: GoogleFonts.poppins(color: labelColor),
                        hintStyle: GoogleFonts.poppins(color: tertiaryColor),
                        prefixIcon:
                            Icon(Icons.person_outline, color: secondaryColor),
                      ),
                      style: GoogleFonts.poppins(
                          color: theme.colorScheme.onSurface),
                      textCapitalization: TextCapitalization.words,
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _passengerPhoneController,
                      decoration: InputDecoration(
                        labelText: 'Téléphone du passager',
                        hintText: 'Ex: 90123456',
                        fillColor: cardBg,
                        filled: true,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                          borderSide: BorderSide(color: borderColor),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                          borderSide: BorderSide(color: borderColor),
                        ),
                        labelStyle: GoogleFonts.poppins(color: labelColor),
                        hintStyle: GoogleFonts.poppins(color: tertiaryColor),
                        prefixIcon:
                            Icon(Icons.phone_outlined, color: secondaryColor),
                      ),
                      style: GoogleFonts.poppins(
                          color: theme.colorScheme.onSurface),
                      keyboardType: TextInputType.phone,
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 20),
            _buildTripSummaryCard(),
            const SizedBox(height: 24),
            Text(
              'Méthode de paiement',
              style: GoogleFonts.poppins(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: Theme.of(context).colorScheme.onSurface,
              ),
            ),
            const SizedBox(height: 12),
            _paymentChip('wallet', 'Crédit (portefeuille)',
                Icons.account_balance_wallet_outlined),
            _paymentChip('cash', 'Espèces', Icons.payments_outlined),
            _paymentChip('nita', 'NITA', Icons.phone_android),
            _paymentChip('amana', 'AMANA', Icons.phone_android),
            const SizedBox(height: 20),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: cardBg,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: borderColor),
              ),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Distance',
                        style: GoogleFonts.poppins(
                          fontSize: 14,
                          color: labelColor,
                        ),
                      ),
                      Text(
                        _estimatedDistance != null
                            ? '${_estimatedDistance!.toStringAsFixed(1)} km'
                            : '—',
                        style: GoogleFonts.poppins(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: Theme.of(context).colorScheme.onSurface,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Durée estimée',
                        style: GoogleFonts.poppins(
                          fontSize: 14,
                          color: labelColor,
                        ),
                      ),
                      Text(
                        _estimatedDuration != null
                            ? '$_estimatedDuration min'
                            : '—',
                        style: GoogleFonts.poppins(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: Theme.of(context).colorScheme.onSurface,
                        ),
                      ),
                    ],
                  ),
                  const Divider(height: 20),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Estimation',
                        style: GoogleFonts.poppins(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: Theme.of(context).colorScheme.onSurface,
                        ),
                      ),
                      Text(
                        _estimatedPrice != null
                            ? '${_estimatedPrice!.toStringAsFixed(0)} FCFA'
                            : (_estimationError ?? '—'),
                        style: GoogleFonts.poppins(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          color: _estimatedPrice != null
                              ? AppTheme.primaryOrange
                              : secondaryColor,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            SizedBox(
              height: 48,
              width: double.infinity,
              child: Semantics(
                button: true,
                label: 'Confirmer la course',
                child: ElevatedButton(
                  onPressed: (_isSubmitting || _estimatedPrice == null)
                      ? null
                      : () {
                          HapticFeedbackHelper.medium();
                          _submitBooking();
                        },
                  style: ElevatedButton.styleFrom(
                    backgroundColor:
                        isDark ? theme.colorScheme.primary : Colors.black,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 20, vertical: 10),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: _isSubmitting
                      ? SizedBox(
                          width: 24,
                          height: 24,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            valueColor:
                                AlwaysStoppedAnimation<Color>(Colors.white),
                          ),
                        )
                      : Text(
                          'Confirmer la course',
                          style: GoogleFonts.poppins(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: Colors.white,
                          ),
                        ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStep3ModeShortcutCard({
    required bool isDark,
    required Color secondaryColor,
  }) {
    final gradientColors = isDark
        ? const [Color(0xFF1E1A15), Color(0xFF2B2118)]
        : const [Color(0xFFFFF8F2), Color(0xFFFFF1E4)];

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: gradientColors,
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: AppTheme.primaryOrange.withOpacity(isDark ? 0.45 : 0.25),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color:
                      AppTheme.primaryOrange.withOpacity(isDark ? 0.2 : 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.flash_on_rounded,
                  color: AppTheme.primaryOrange,
                  size: 18,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Raccourci mode et places',
                  style: GoogleFonts.poppins(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: isDark ? Colors.white : AppTheme.primaryBlack,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Modifiez rapidement le mode et le nombre de places avant confirmation.',
            style: GoogleFonts.poppins(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: secondaryColor,
            ),
          ),
          const SizedBox(height: 10),
          _buildRideModeCompactSelector(),
        ],
      ),
    );
  }

  Widget _buildRideModeLargeCard({
    required String mode,
    required String title,
    required String subtitle,
    required String details,
    required IconData icon,
  }) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final isSelected = _rideMode == mode;
    final cardBg = isDark ? AppTheme.darkCard : Colors.white;
    final borderColor = isSelected
        ? AppTheme.primaryOrange
        : (isDark ? AppTheme.darkBorder : AppTheme.grey200);
    final titleColor =
        isSelected ? AppTheme.primaryOrange : theme.colorScheme.onSurface;
    final secondaryColor =
        isDark ? AppTheme.darkTextSecondary : AppTheme.grey600;

    return InkWell(
      onTap: () async {
        HapticFeedbackHelper.light();
        await _setRideMode(mode);
      },
      borderRadius: BorderRadius.circular(14),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: isSelected ? AppTheme.primaryOrange.withOpacity(0.1) : cardBg,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: borderColor, width: isSelected ? 1.6 : 1),
        ),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: isSelected
                    ? AppTheme.primaryOrange.withOpacity(0.15)
                    : AppTheme.accentGold.withOpacity(0.15),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, color: AppTheme.primaryOrange, size: 24),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          title,
                          style: GoogleFonts.poppins(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: titleColor,
                          ),
                        ),
                      ),
                      if (isSelected)
                        const Icon(Icons.check_circle,
                            color: AppTheme.primaryOrange, size: 20),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    subtitle,
                    style: GoogleFonts.poppins(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: theme.colorScheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    details,
                    style: GoogleFonts.poppins(
                      fontSize: 12,
                      color: secondaryColor,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRideModeCompactSelector() {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cardBg = isDark ? AppTheme.darkCard : Colors.white;
    final borderColor = isDark ? AppTheme.darkBorder : AppTheme.grey200;
    final secondaryColor =
        isDark ? AppTheme.darkTextSecondary : AppTheme.grey600;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor, width: 1.2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.tune_rounded, color: AppTheme.primaryOrange, size: 18),
              const SizedBox(width: 8),
              Text(
                'Mode de course',
                style: GoogleFonts.poppins(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: theme.colorScheme.onSurface,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'Mode',
            style: GoogleFonts.poppins(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: secondaryColor,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ChoiceChip(
                label: const Text('Normal'),
                selected: _rideMode == 'normal',
                selectedColor: AppTheme.primaryOrange.withOpacity(0.18),
                onSelected: (_) => _setRideMode('normal'),
              ),
              ChoiceChip(
                label: const Text('Seul'),
                selected: _rideMode == 'solo',
                selectedColor: AppTheme.primaryOrange.withOpacity(0.18),
                onSelected: (_) => _setRideMode('solo'),
              ),
            ],
          ),
          if (!_isSoloMode) ...[
            const SizedBox(height: 8),
            _buildSeatSelectorCard(
              compact: true,
              title: 'Places',
              subtitle: '$_seatsRequested/$_maxSeatsNormal',
            ),
          ] else ...[
            const SizedBox(height: 6),
            Text(
              'Mode seul activé: véhicule privatisé',
              style: GoogleFonts.poppins(
                fontSize: 12,
                color: secondaryColor,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSeatSelectorCard({
    required bool compact,
    required String title,
    required String subtitle,
  }) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cardBg = isDark ? AppTheme.darkCard : const Color(0xFFFFFBF7);
    final borderColor = isDark ? AppTheme.darkBorder : AppTheme.grey200;
    final secondaryColor =
        isDark ? AppTheme.darkTextSecondary : AppTheme.grey700;

    return Container(
      padding: EdgeInsets.all(compact ? 10 : 14),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color:
              isDark ? borderColor : AppTheme.primaryOrange.withOpacity(0.26),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.event_seat_outlined,
                  color: AppTheme.primaryOrange, size: compact ? 16 : 18),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: GoogleFonts.poppins(
                    fontSize: compact ? 12 : 14,
                    fontWeight: FontWeight.w600,
                    color: theme.colorScheme.onSurface,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  subtitle,
                  textAlign: TextAlign.right,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.poppins(
                    fontSize: compact ? 12 : 13,
                    color: secondaryColor,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: List.generate(_maxSeatsNormal, (index) {
              final seatCount = index + 1;
              final isSelected = _seatsRequested == seatCount;
              return SizedBox(
                width: compact ? 44 : 48,
                child: ChoiceChip(
                  label: Text(
                    '$seatCount',
                    textAlign: TextAlign.center,
                  ),
                  selected: isSelected,
                  showCheckmark: false,
                  backgroundColor:
                      isDark ? AppTheme.darkSurfaceContainer : Colors.white,
                  selectedColor:
                      AppTheme.primaryOrange.withOpacity(isDark ? 0.28 : 0.20),
                  side: BorderSide(
                    color: isSelected
                        ? AppTheme.primaryOrange
                        : (isDark ? AppTheme.darkBorder : AppTheme.grey300),
                    width: isSelected ? 1.5 : 1,
                  ),
                  labelStyle: GoogleFonts.poppins(
                    fontSize: compact ? 13 : 14,
                    fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
                    color: isDark ? Colors.white : AppTheme.primaryBlack,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(compact ? 10 : 11),
                  ),
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  onSelected: (_) async {
                    HapticFeedbackHelper.light();
                    if (_seatsRequested == seatCount) return;
                    setState(() => _seatsRequested = seatCount);
                    await _calculateRouteAndPrice();
                  },
                ),
              );
            }),
          ),
        ],
      ),
    );
  }

  /// Carte récapitulatif trajet : départ → destination, design soigné + lien « Changer l'itinéraire »
  Widget _buildTaxiCategoryCard({
    required String category,
    required String iconPath,
    required String label,
    required String desc,
  }) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cardBg = isDark ? AppTheme.darkCard : Colors.white;
    final borderColor = isDark ? AppTheme.darkBorder : AppTheme.grey200;
    final labelColor = isDark ? AppTheme.darkTextSecondary : AppTheme.grey700;
    final tertiaryColor = isDark ? AppTheme.darkTextTertiary : AppTheme.grey500;

    final isSelected = _taxiCategory == category;
    final color = category == 'vip'
        ? AppTheme.accentGold
        : category == 'standard'
            ? AppTheme.primaryOrange
            : labelColor;
    return GestureDetector(
      onTap: () async {
        HapticFeedbackHelper.light();
        if (_taxiCategory != category) {
          setState(() => _taxiCategory = category);
          await _calculateRouteAndPrice();
        }
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
        decoration: BoxDecoration(
          color: isSelected ? color.withOpacity(0.12) : cardBg,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isSelected ? color : borderColor,
            width: isSelected ? 2 : 1,
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 36,
              height: 36,
              child: Image.asset(
                iconPath,
                fit: BoxFit.contain,
                errorBuilder: (_, __, ___) =>
                    Icon(Icons.directions_car, color: color, size: 28),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              label,
              style: GoogleFonts.poppins(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: isSelected ? color : labelColor,
              ),
              textAlign: TextAlign.center,
            ),
            Text(
              desc,
              style: GoogleFonts.poppins(
                fontSize: 10,
                color: tertiaryColor,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTripSummaryCard() {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cardBg = isDark ? AppTheme.darkCard : Colors.white;

    final from = _pickupAddress.isEmpty ? 'Point de départ' : _pickupAddress;
    final to =
        _destinationAddress.isEmpty ? 'Destination' : _destinationAddress;
    return Material(
      elevation: 0,
      borderRadius: BorderRadius.circular(16),
      color: cardBg,
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppTheme.primaryOrange.withOpacity(0.25)),
          gradient: isDark
              ? null
              : LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    AppTheme.primaryOrange.withOpacity(0.06),
                    Colors.white,
                    AppTheme.primaryOrange.withOpacity(0.03),
                  ],
                ),
          color: isDark ? cardBg : null,
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: Stack(
            children: [
              Positioned(
                left: 0,
                top: 0,
                bottom: 0,
                width: 4,
                child: Container(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        AppTheme.primaryOrange,
                        AppTheme.primaryOrange.withOpacity(0.5),
                      ],
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 18, 16, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.route_rounded,
                          size: 22,
                          color: AppTheme.primaryOrange,
                        ),
                        const SizedBox(width: 10),
                        Text(
                          'Votre trajet',
                          style: GoogleFonts.poppins(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: Theme.of(context).colorScheme.onSurface,
                            letterSpacing: -0.3,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Column(
                          children: [
                            _buildUberPointBadge(
                              label: 'A',
                              color: const Color(0xFF34C759),
                            ),
                            Container(
                              width: 2,
                              height: 28,
                              margin: const EdgeInsets.symmetric(vertical: 2),
                              decoration: BoxDecoration(
                                color: theme.brightness == Brightness.dark
                                    ? AppTheme.darkBorder
                                    : AppTheme.grey300,
                                borderRadius: BorderRadius.circular(1),
                              ),
                            ),
                            _buildUberPointBadge(
                              label: 'B',
                              color: const Color(0xFFFF3B30),
                            ),
                          ],
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                from,
                                style: GoogleFonts.poppins(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color:
                                      Theme.of(context).colorScheme.onSurface,
                                ),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                              const SizedBox(height: 20),
                              Text(
                                to,
                                style: GoogleFonts.poppins(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color:
                                      Theme.of(context).colorScheme.onSurface,
                                ),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        _buildSummaryTag(
                          icon: Icons.tune,
                          label: _isSoloMode ? 'Mode seul' : 'Mode normal',
                        ),
                        if (!_isSoloMode)
                          _buildSummaryTag(
                            icon: Icons.event_seat_outlined,
                            label: '$_seatsRequested place(s)',
                          ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Center(
                      child: TextButton.icon(
                        onPressed: () {
                          HapticFeedbackHelper.light();
                          setState(() => _step = 1);
                        },
                        icon: Icon(Icons.edit_location_alt_outlined,
                            size: 18, color: AppTheme.primaryOrange),
                        label: Text(
                          'Changer l\'itinéraire',
                          style: GoogleFonts.poppins(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: AppTheme.primaryOrange,
                          ),
                        ),
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 6),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSummaryTag({
    required IconData icon,
    required String label,
  }) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: isDark ? AppTheme.darkCard : AppTheme.grey100,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: AppTheme.primaryOrange),
          const SizedBox(width: 6),
          Text(
            label,
            style: GoogleFonts.poppins(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: theme.colorScheme.onSurface,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildUberPointBadge({
    required String label,
    required Color color,
  }) {
    return Container(
      width: 20,
      height: 20,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 2),
        boxShadow: [
          BoxShadow(
            color: color.withOpacity(0.32),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Text(
        label,
        style: GoogleFonts.poppins(
          fontSize: 10,
          fontWeight: FontWeight.w700,
          color: Colors.white,
        ),
      ),
    );
  }

  Future<void> _pickPassengerFromContacts() async {
    final hasPermission =
        await FlutterContacts.requestPermission(readonly: true);
    if (!hasPermission) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
                'Accès aux contacts refusé. Saisissez le passager à la main.'),
          ),
        );
      }
      return;
    }
    final contact = await FlutterContacts.openExternalPick();
    if (contact == null || !mounted) return;
    if (contact.phones.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text(
                  'Ce contact n\'a pas de numéro. Saisissez-le à la main.')),
        );
      }
      return;
    }
    String name = contact.displayName;
    if (name.isEmpty) {
      final n = contact.name;
      name = [n.first, n.last].where((s) => s.isNotEmpty).join(' ').trim();
    }
    if (name.isEmpty) name = 'Passager';
    final rawPhone = contact.phones.first.number.replaceAll(RegExp(r'\D'), '');
    String phone = rawPhone;
    if (rawPhone.length == 8 && !rawPhone.startsWith('0')) {
      phone = '+227$rawPhone';
    } else if (rawPhone.startsWith('227')) {
      phone = '+$rawPhone';
    } else if (rawPhone.startsWith('00227')) {
      phone = '+${rawPhone.substring(2)}';
    } else if (rawPhone.isNotEmpty && !rawPhone.startsWith('+')) {
      phone = rawPhone;
    }
    _passengerNameController.text = name;
    _passengerPhoneController.text = phone;
    setState(() {});
  }

  Widget _buildPill({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    final theme = Theme.of(context);
    final pillBg = theme.brightness == Brightness.dark
        ? AppTheme.darkCard
        : AppTheme.grey100;
    return Material(
      color: pillBg,
      borderRadius: BorderRadius.circular(24),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(24),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon,
                  size: 20, color: Theme.of(context).colorScheme.onSurface),
              const SizedBox(width: 8),
              Text(
                label,
                style: GoogleFonts.poppins(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: Theme.of(context).colorScheme.onSurface,
                ),
              ),
              const SizedBox(width: 4),
              Icon(Icons.arrow_drop_down,
                  color: Theme.of(context).colorScheme.onSurface),
            ],
          ),
        ),
      ),
    );
  }

  Widget _paymentChip(String value, String label, IconData icon) {
    final selected = _paymentMethod == value;
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final chipBg = isDark ? AppTheme.darkCard : AppTheme.grey100;
    final iconColor = selected
        ? theme.colorScheme.onSurface
        : (isDark ? AppTheme.darkTextSecondary : AppTheme.grey600);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: selected ? AppTheme.accentGold.withOpacity(0.2) : chipBg,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          onTap: () => setState(() => _paymentMethod = value),
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Row(
              children: [
                Icon(icon, size: 24, color: iconColor),
                const SizedBox(width: 12),
                Text(
                  label,
                  style: GoogleFonts.poppins(
                    fontSize: 15,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                ),
                const Spacer(),
                if (selected)
                  Icon(Icons.check_circle,
                      color: AppTheme.accentGold, size: 22),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RefonteStepDot extends StatelessWidget {
  const _RefonteStepDot({required this.active, required this.width});

  final bool active;
  final double width;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 8,
      width: width,
      decoration: BoxDecoration(
        color: active
            ? AppTheme.primaryOrange
            : AppTheme.primaryOrange.withOpacity(0.3),
        borderRadius: BorderRadius.circular(999),
      ),
    );
  }
}
