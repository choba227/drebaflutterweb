import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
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
import '../../../../core/utils/locked_price_helper.dart';
import '../../../../core/services/session_service.dart';
import '../../../../core/services/saved_places_service.dart';
import '../../../../core/services/client_outstanding_service.dart';
import '../../../../core/services/wallet_service.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/dreba_vehicle_image.dart';
import '../../../../core/utils/app_navigation_helper.dart';
import '../../../../core/utils/haptic_feedback_helper.dart';
import '../../../../core/widgets/modern_map_widget.dart';
import '../../../../core/utils/map_uber_style_helper.dart';
import '../../../../core/widgets/theme_shortcut_button.dart';
import '../../../../core/services/frequent_places_service.dart';
import '../../../../core/services/search_history_service.dart';
import '../../../client/presentation/widgets/frequent_place_suggestion_banner.dart';
import '../widgets/reservation_quick_places_row.dart';
import '../widgets/reservation_quote_preview_card.dart';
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

  /// Destination pré-remplie (re-book) : { latitude, longitude, address }.
  final Map<String, dynamic>? initialDestination;

  /// Appelé au clic sur la cloche (notifications) dans l'AppBar quand embedded.
  final VoidCallback? onNotificationsPressed;

  /// Appelé au clic sur favoris dans l'AppBar quand embedded.
  final VoidCallback? onFavoritesPressed;

  /// Appelé au clic sur déconnexion dans l'AppBar quand embedded.
  final VoidCallback? onLogoutPressed;

  const ReservationUberFlowPage({
    super.key,
    this.initialPlace,
    this.asPickup = true,
    this.embeddedInDashboard = false,
    this.initialPickup,
    this.initialDestination,
    this.onNotificationsPressed,
    this.onFavoritesPressed,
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
  /// Coordonnées figées après sélection dans la recherche (évite écrasement carte).
  bool _pickupCoordsLocked = false;
  bool _destinationCoordsLocked = false;
  double? _lastPickupAccuracy;
  Timer? _pickupRefinementTimer;
  static const int _maxPickupRefinements = 4;
  int _pickupRefinementCount = 0;
  static const double _goodAccuracyMeters = 10.0;
  String _rideFor = 'me';
  final _passengerNameController = TextEditingController();
  final _passengerPhoneController = TextEditingController();

  int _seatsRequested = 1;

  // Options et confirmation (étape 3)
  String _taxiCategory = 'simple'; // simple, standard, vip
  String _paymentMethod = 'wallet';
  String _paymentTiming = 'after';
  double? _estimatedPrice;
  RidePriceResult? _lastPriceResult;
  double? _estimatedDistance;
  int? _estimatedDuration;
  double? _walletBalance;
  double _outstandingAmount = 0;
  List<Map<String, dynamic>> _outstandingLines = [];
  bool _isLoadingWalletBalance = false;
  bool _isSubmitting = false;
  bool _isCalculatingRoute = false;
  String? _estimationError;

  /// Devis verrouillé après la première estimation (évite recalculs API/Haversine aux étapes suivantes).
  bool _priceQuoteLocked = false;
  DateTime? _quotedRideDateTime;
  String? _quotedRouteKey;

  /// Médiane orange pickup → destination (étape 1)
  Set<Polyline> _routePolylines = {};
  Timer? _routeDebounce;
  LatLng? _cachedRoutePickup;
  LatLng? _cachedRouteDest;

  /// Mode économie : connexion faible → style léger + polyline fine (aucun impact sur précision).
  bool _isWeakConnection = false;
  StreamSubscription<List<ConnectivityResult>>? _connectivitySubscription;

  /// Évite de géocoder / déplacer la destination lors d'un recentrage programmé (GPS, retour page).
  bool _suppressCameraIdle = false;
  bool _ignoreNextCameraMoveStarted = false;
  bool _userIsPanningMap = false;
  /// Bloque le repli du panneau recherche lors d'un centrage programmé (chip, suggestion).
  bool _suppressFormCollapse = false;

  /// Carte étape 1 : chargement / fallback web.
  bool _mapReady = false;
  bool _mapLoadTimedOut = false;
  int _mapRetryKey = 0;
  Timer? _webMapTimeout;

  /// Aperçu devis étape 1 (avant Continuer).
  double? _previewDistanceKm;
  int? _previewDurationMin;
  double? _previewEstimatedPrice;
  bool _isLoadingQuotePreview = false;
  Timer? _quotePreviewDebounce;

  List<SavedPlace> _savedPlaces = [];
  FrequentPlace? _frequentPlaceSuggestion;
  List<SearchHistoryEntry> _recentSearches = [];

  static const double _kMinTripDistanceMeters = 200.0;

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
    _applyInitialDestination();
    _initConnectivity();
    _loadQuickPlaces();
    _startWebMapTimeout();
  }

  void _startWebMapTimeout() {
    _webMapTimeout?.cancel();
    if (!kIsWeb) return;
    _webMapTimeout = Timer(const Duration(seconds: 12), () {
      if (!mounted || _mapReady) return;
      setState(() => _mapLoadTimedOut = true);
    });
  }

  Future<void> _loadQuickPlaces() async {
    final saved = await SavedPlacesService.getSavedPlaces();
    final frequent = await FrequentPlacesService.getSuggestion();
    final recent = await SearchHistoryService.getRecent();
    if (!mounted) return;
    setState(() {
      _savedPlaces = saved;
      _frequentPlaceSuggestion = frequent;
      _recentSearches = recent;
    });
  }

  Future<void> _recordAddressHistory({
    required String address,
    required double latitude,
    required double longitude,
  }) async {
    await SearchHistoryService.record(
      address: address,
      latitude: latitude,
      longitude: longitude,
    );
    final recent = await SearchHistoryService.getRecent();
    if (mounted) setState(() => _recentSearches = recent);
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

  /// Départ choisi explicitement : « Ma position » (GPS) ou suggestion verrouillée.
  bool get _isPickupExplicitlyChosen =>
      _pickupLocation != null &&
      (_pickupFromMyPosition || _pickupCoordsLocked);

  /// Destination choisie explicitement : suggestion, validation champ, ou carte.
  bool get _isDestinationExplicitlyChosen =>
      _destinationLocation != null && _destinationCoordsLocked;

  bool get _canProceedToStep2 =>
      _isPickupExplicitlyChosen && _isDestinationExplicitlyChosen;

  void _invalidatePriceQuote() {
    _estimatedPrice = null;
    _lastPriceResult = null;
    _estimatedDistance = null;
    _estimatedDuration = null;
    _priceQuoteLocked = false;
    _quotedRouteKey = null;
    _estimationError = null;
    _previewDistanceKm = null;
    _previewDurationMin = null;
    _previewEstimatedPrice = null;
    _scheduleQuotePreview();
  }

  String? _addressValidationError() {
    if (!_isPickupExplicitlyChosen) {
      return 'Choisissez un point de départ dans les suggestions ou utilisez « Ma position ».';
    }
    if (!_isDestinationExplicitlyChosen) {
      return 'Choisissez une destination dans les suggestions ou placez le repère sur la carte.';
    }
    return null;
  }

  String _continueHelperText() {
    if (!_isPickupExplicitlyChosen) {
      return 'Choisissez un départ (suggestion ou « Ma position »).';
    }
    if (!_isDestinationExplicitlyChosen) {
      return 'Choisissez une destination (suggestion ou repère sur la carte).';
    }
    return 'Adresses confirmées — vous pouvez continuer.';
  }

  Widget _buildAddressFieldStatus({required bool isLocked}) {
    return Container(
      width: 22,
      height: 22,
      decoration: BoxDecoration(
        color: isLocked
            ? AppTheme.primaryGreen.withValues(alpha: 0.15)
            : AppTheme.primaryOrange.withValues(alpha: 0.12),
        shape: BoxShape.circle,
      ),
      child: Icon(
        isLocked ? Icons.check_rounded : Icons.more_horiz_rounded,
        size: 14,
        color: isLocked ? AppTheme.primaryGreen : AppTheme.primaryOrange,
      ),
    );
  }

  String? _validateTripGeometry() {
    final pickup = _pickupLocation;
    final dest = _destinationLocation;
    if (pickup == null || dest == null) {
      return 'Adresses incomplètes.';
    }
    if (!MapBounds.containsPosition(pickup)) {
      return 'Le point de départ doit être à Niamey.';
    }
    if (!MapBounds.containsPosition(dest)) {
      return 'La destination doit être à Niamey.';
    }
    final distM = RouteService.calculateDistance(
      pickup.latitude,
      pickup.longitude,
      dest.latitude,
      dest.longitude,
    );
    if (distM < _kMinTripDistanceMeters) {
      return 'Trajet trop court (min. ${_kMinTripDistanceMeters.round()} m). Vérifiez les adresses.';
    }
    return null;
  }

  void _scheduleQuotePreview() {
    if (!_canProceedToStep2) {
      setState(() {
        _previewDistanceKm = null;
        _previewDurationMin = null;
        _previewEstimatedPrice = null;
        _isLoadingQuotePreview = false;
      });
      return;
    }
    _quotePreviewDebounce?.cancel();
    _quotePreviewDebounce = Timer(const Duration(milliseconds: 500), () {
      _loadQuotePreview();
    });
  }

  Future<void> _loadQuotePreview() async {
    if (!_canProceedToStep2 ||
        _pickupLocation == null ||
        _destinationLocation == null) {
      return;
    }
    if (mounted) setState(() => _isLoadingQuotePreview = true);
    try {
      final result = await RouteService.calculateRoute(
        startLat: _pickupLocation!.latitude,
        startLng: _pickupLocation!.longitude,
        endLat: _destinationLocation!.latitude,
        endLng: _destinationLocation!.longitude,
      );
      if (!mounted) return;
      double distanceKm = 0;
      int durationMin = 0;
      if (result != null) {
        final distanceM = (result['distance'] as num?)?.toDouble() ?? 0;
        final durationSec = (result['duration'] as num?)?.toDouble() ?? 0;
        distanceKm = distanceM / 1000;
        durationMin = (durationSec / 60).ceil().clamp(1, 999);
      } else {
        final distM = RouteService.calculateDistance(
          _pickupLocation!.latitude,
          _pickupLocation!.longitude,
          _destinationLocation!.latitude,
          _destinationLocation!.longitude,
        );
        distanceKm = distM / 1000;
        durationMin = (distanceKm / 0.45).ceil().clamp(1, 999);
      }
      final priceResult = await PricingService.calculatePrice(
        distanceKm: distanceKm,
        durationMinutes: durationMin,
        serviceCategory: 'simple',
        rideMode: 'solo',
        isAirportTrip: PricingService.isAirportRideFromAddresses(
          pickupAddress: _pickupAddress,
          destinationAddress: _destinationAddress,
        ),
      );
      if (!mounted) return;
      setState(() {
        _previewDistanceKm = distanceKm;
        _previewDurationMin = durationMin;
        _previewEstimatedPrice = priceResult.finalPrice;
        _isLoadingQuotePreview = false;
      });
    } catch (_) {
      if (mounted) setState(() => _isLoadingQuotePreview = false);
    }
  }

  Future<void> _centerOnMyLocationOnly() async {
    if (_pickupLocation == null) {
      await _useMyLocationForPickup();
      return;
    }
    await _moveMapTo(_pickupLocation!, programmatic: true);
  }

  void _applyQuickPlaceSelection({
    required String address,
    required double latitude,
    required double longitude,
    required bool asPickup,
  }) {
    final point = LatLng(latitude, longitude);
    if (!MapBounds.containsPosition(point)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Ce lieu est hors de la zone de service (Niamey).'),
          backgroundColor: AppTheme.errorRed,
        ),
      );
      return;
    }
    HapticFeedbackHelper.light();
    FocusScope.of(context).unfocus();
    if (asPickup) {
      setState(() {
        _pickupFromMyPosition = false;
        _pickupLocation = point;
        _pickupAddress = address;
        _pickupController.text = address;
        _pickupCoordsLocked = true;
        _showPickupSuggestions = false;
        _showDestinationSuggestions = false;
        _formCollapsed = false;
        _invalidatePriceQuote();
      });
    } else {
      setState(() {
        _destinationLocation = point;
        _destinationAddress = address;
        _destinationController.text = address;
        _destinationCoordsLocked = true;
        _centerDestination = _sanitizeCenter(point);
        _showPickupSuggestions = false;
        _showDestinationSuggestions = false;
        _formCollapsed = false;
        _invalidatePriceQuote();
      });
      _moveMapTo(_centerDestination, programmatic: true);
    }
    _recordAddressHistory(
      address: address,
      latitude: latitude,
      longitude: longitude,
    );
    _scheduleRoutePolyline();
    _scheduleQuotePreview();
  }

  Widget? _buildWalletEarlyWarning() {
    if (!_isDestinationExplicitlyChosen || _walletBalance == null) {
      return null;
    }
    final est = _previewEstimatedPrice ?? _estimatedPrice;
    if (est == null) return null;
    final totalDue = est + _outstandingAmount;
    if (_walletBalance! >= totalDue) return null;
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppTheme.errorRed.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.errorRed.withValues(alpha: 0.25)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.account_balance_wallet_outlined,
              size: 18, color: AppTheme.errorRed),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              _outstandingAmount > 0
                  ? 'Solde ${_walletBalance!.toStringAsFixed(0)} F — course ~${est.toStringAsFixed(0)} F + régularisation ${_outstandingAmount.toStringAsFixed(0)} F requis.'
                  : 'Solde insuffisant (${_walletBalance!.toStringAsFixed(0)} F) pour une course wallet (~${est.toStringAsFixed(0)} F).',
              style: GoogleFonts.poppins(
                fontSize: 11,
                color: AppTheme.errorRed,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _retryMapLoad() {
    setState(() {
      _mapLoadTimedOut = false;
      _mapReady = false;
      _mapRetryKey++;
    });
    _startWebMapTimeout();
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
      _pickupCoordsLocked = true;
      setState(() {});
    }
  }

  void _applyInitialDestination() {
    final dest = widget.initialDestination;
    if (dest == null) return;
    final lat = (dest['latitude'] as num?)?.toDouble();
    final lng = (dest['longitude'] as num?)?.toDouble();
    final address = (dest['address'] as String?) ?? '';
    if (lat != null && lng != null) {
      _destinationLocation = LatLng(lat, lng);
      _destinationAddress = address;
      _destinationController.text = address;
      _centerDestination = _sanitizeCenter(LatLng(lat, lng));
      _destinationCoordsLocked = true;
      _step = 2;
      setState(() {});
      _scheduleRoutePolyline();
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
      _pickupCoordsLocked = true;
    } else {
      _centerDestination = _sanitizeCenter(point);
      _destinationAddress = place.address;
      _destinationController.text = place.address;
      _destinationLocation = point;
      _destinationCoordsLocked = true;
    }
    setState(() {});
    _scheduleRoutePolyline();
  }

  Future<void> _loadSessionAndLocation() async {
    final phoneE164 = await SessionService.getClientPhoneE164();
    final clientId = await SessionService.getClientId();
    final name = await SessionService.getClientName();
    if (phoneE164 == null && clientId == null) {
      if (mounted) AppNavigationHelper.openClientLogin(context);
      return;
    }
    final phone8 = phoneE164
            ?.replaceAll('+227', '')
            .replaceAll(RegExp(r'\D'), '') ??
        '';
    final effectiveClientId = clientId ?? (phone8.length >= 8 ? phone8 : null);
    if (effectiveClientId == null || effectiveClientId.isEmpty) {
      if (mounted) AppNavigationHelper.openClientLogin(context);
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
          _pickupCoordsLocked = false;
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
          } else if (wasPickupNull) {
            // Centrer la carte une fois sur l'utilisateur sans pré-remplir la destination.
            final userPoint = _sanitizeCenter(_pickupLocation ?? pickup);
            _centerDestination = userPoint;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted && _pickupLocation != null) {
                _moveMapTo(_pickupLocation!, programmatic: true);
              }
            });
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
      final outstanding =
          await ClientOutstandingService.getOutstandingAmount(clientId);
      final lines =
          await ClientOutstandingService.getPendingCharges(clientId);
      if (!mounted) return;
      setState(() {
        _walletBalance = balance;
        _outstandingAmount = outstanding;
        _outstandingLines = lines;
      });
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

  double get _walletTotalDue {
    final est = _estimatedPrice ?? 0.0;
    return est + _outstandingAmount;
  }

  bool _isWalletInsufficientForCurrentEstimate() {
    if (_walletBalance == null || _estimatedPrice == null) return false;
    return _walletBalance! < _walletTotalDue;
  }

  String? _step2WalletWarningText() {
    if (_estimatedPrice == null || !_isWalletInsufficientForCurrentEstimate()) {
      return null;
    }
    final extra = _outstandingAmount > 0
        ? ' (course ${_estimatedPrice!.toStringAsFixed(0)} + régularisation ${_outstandingAmount.toStringAsFixed(0)} F)'
        : '';
    return 'Solde insuffisant${_walletTotalDue > 0 ? ' : ${_walletTotalDue.toStringAsFixed(0)} FCFA requis$extra' : ''}.';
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
    _webMapTimeout?.cancel();
    _quotePreviewDebounce?.cancel();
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
          if (!_destinationCoordsLocked) {
            _destinationLocation = _centerDestination;
          }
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
          if (!_destinationCoordsLocked) {
            _destinationLocation = _centerDestination;
          }
          _isLoadingAddress = false;
        });
        _scheduleRoutePolyline();
      }
    }
  }

  void _scheduleRoutePolyline() {
    if (_pickupLocation == null || _destinationLocation == null) return;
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
      final points = RouteService.displayPolyline(result);
      if (points == null) {
        if (mounted) {
          setState(() {
            _routePolylines = {};
            _cachedRoutePickup = null;
            _cachedRouteDest = null;
          });
        }
        return;
      }
      if (!mounted) return;
      setState(() {
        _routePolylines = {
          Polyline(
            polylineId: const PolylineId('pickup-destination'),
            points: points,
            width: _isWeakConnection ? 5 : 6,
            color: AppTheme.primaryOrange,
            geodesic: true,
          ),
        };
        _cachedRoutePickup = _pickupLocation;
        _cachedRouteDest = _destinationLocation;
      });
      await _fitMapToRouteIfNeeded();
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
      _destinationCoordsLocked = true;
      _destinationLocation = _centerDestination;
      _destinationSuggestions = [];
      _showDestinationSuggestions = false;
      _invalidatePriceQuote();
    });
    _moveMapTo(_centerDestination);
    _loadAddressForCenter();
  }

  LatLng? _lastCameraTarget;
  double? _lastCameraZoom;

  void _onCameraMoveStarted() {
    if (_ignoreNextCameraMoveStarted) {
      _ignoreNextCameraMoveStarted = false;
      return;
    }
    _userIsPanningMap = true;
  }

  void _onCameraMove(CameraPosition position) {
    _lastCameraTarget = position.target;
    _lastCameraZoom = position.zoom;
    final keepExpanded = _isAddressFieldFocused ||
        _showPickupSuggestions ||
        _showDestinationSuggestions ||
        _suppressFormCollapse;
    if (!_formCollapsed && !keepExpanded) {
      _formReappearTimer?.cancel();
      setState(() => _formCollapsed = true);
    }
  }

  void _onCameraIdle() {
    if (_suppressCameraIdle) {
      _suppressCameraIdle = false;
      _suppressFormCollapse = false;
      return;
    }
    if (_lastCameraTarget == null) return;
    if (!MapBounds.containsPosition(_lastCameraTarget!)) return;
    if (_destinationCoordsLocked || _pickupFocusNode.hasFocus) return;
    _geocodeDebounce?.cancel();
    _geocodeDebounce = Timer(const Duration(milliseconds: 120), () async {
      if (!mounted || _lastCameraTarget == null) return;
      if (_destinationCoordsLocked || _pickupFocusNode.hasFocus) return;
      final target = _lastCameraTarget!;
      setState(() {
        _centerDestination = target;
        _destinationLocation = target;
        if (_userIsPanningMap) {
          _destinationCoordsLocked = true;
          _userIsPanningMap = false;
          _invalidatePriceQuote();
        }
      });
      _loadAddressForCenter();
      _scheduleRoutePolyline();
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
      _destinationCoordsLocked = true;
      _centerDestination = _sanitizeCenter(_destinationLocation!);
      _destinationSuggestions = [];
      _showDestinationSuggestions = false;
      if (_formCollapsed) _formCollapsed = false;
      _invalidatePriceQuote();
    });
    FocusScope.of(context).unfocus();
    _moveMapTo(_centerDestination, programmatic: true);
    _recordAddressHistory(
      address: s.address,
      latitude: s.latitude,
      longitude: s.longitude,
    );
    _scheduleRoutePolyline();
  }

  /// Validation explicite du champ destination (Entrée) : exige une suggestion ou la carte.
  Future<void> _geocodeDestinationFromField() async {
    if (_destinationCoordsLocked && _destinationLocation != null) return;
    if (_destinationSuggestions.isNotEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Sélectionnez une adresse dans les suggestions ou placez le repère sur la carte.',
            ),
            backgroundColor: AppTheme.errorRed,
          ),
        );
      }
      return;
    }
    final txt = _destinationController.text.trim();
    if (txt.length < 2) return;
    if (_isLoadingAddress) return;
    if (!mounted) return;
    FocusScope.of(context).unfocus();
    setState(() => _isLoadingAddress = true);
    try {
      final match = await AddressSearchService.resolveBestMatch(txt);
      if (match != null &&
          mounted &&
          MapBounds.containsPosition(
              LatLng(match.latitude, match.longitude))) {
        final point = LatLng(match.latitude, match.longitude);
        HapticFeedbackHelper.light();
        setState(() {
          _destinationLocation = point;
          _destinationCoordsLocked = true;
          _centerDestination = _sanitizeCenter(point);
          _destinationAddress = match.address;
          _destinationController.text = match.address;
          _destinationSuggestions = [];
          _showDestinationSuggestions = false;
          _isLoadingAddress = false;
          _invalidatePriceQuote();
        });
        _moveMapTo(_centerDestination, programmatic: true);
        _scheduleRoutePolyline();
      } else if (mounted) {
        setState(() => _isLoadingAddress = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Adresse introuvable. Choisissez une suggestion ou la carte.',
            ),
            backgroundColor: AppTheme.errorRed,
          ),
        );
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
      _pickupCoordsLocked = true;
      _pickupSuggestions = [];
      _showPickupSuggestions = false;
      _invalidatePriceQuote();
    });
    FocusScope.of(context).unfocus();
    _recordAddressHistory(
      address: s.address,
      latitude: s.latitude,
      longitude: s.longitude,
    );
    _scheduleRoutePolyline();
  }
  Set<Marker> _buildStep1Markers() {
    final pickup = _pickupLocation;
    if (pickup == null) return const {};
    return {
      MapUberStyleHelper.clientLocationMarker(
        id: const MarkerId('client_location'),
        position: pickup,
      ),
    };
  }

  Set<Circle> _buildStep1LocationCircles() {
    final pickup = _pickupLocation;
    if (pickup == null) return const {};
    const blue = Color(0xFF2196F3);
    return {
      Circle(
        circleId: const CircleId('client_location_halo'),
        center: pickup,
        radius: 38,
        fillColor: blue.withValues(alpha: 0.12),
        strokeColor: blue.withValues(alpha: 0.35),
        strokeWidth: 2,
      ),
    };
  }

  Future<void> _fitMapToRouteIfNeeded() async {
    final pickup = _pickupLocation;
    final dest = _destinationLocation;
    if (pickup == null || dest == null || _samePoint(pickup, dest)) return;
    // Ne pas bouger la carte tant que la destination n'est pas choisie explicitement.
    if (!_destinationCoordsLocked &&
        _destinationController.text.trim().isEmpty) {
      return;
    }
    try {
      final ctrl = await _mapCompleter.future;
      final southLat = pickup.latitude < dest.latitude
          ? pickup.latitude
          : dest.latitude;
      final northLat = pickup.latitude > dest.latitude
          ? pickup.latitude
          : dest.latitude;
      final westLng = pickup.longitude < dest.longitude
          ? pickup.longitude
          : dest.longitude;
      final eastLng = pickup.longitude > dest.longitude
          ? pickup.longitude
          : dest.longitude;
      await ctrl.animateCamera(
        CameraUpdate.newLatLngBounds(
          LatLngBounds(
            southwest: LatLng(southLat, westLng),
            northeast: LatLng(northLat, eastLng),
          ),
          72,
        ),
      );
    } catch (_) {}
  }

  Future<void> _moveMapTo(LatLng target, {bool programmatic = false}) async {
    if (programmatic) {
      _suppressCameraIdle = true;
      _ignoreNextCameraMoveStarted = true;
      _suppressFormCollapse = true;
    }
    try {
      final ctrl = await _mapCompleter.future;
      await ctrl.animateCamera(
        CameraUpdate.newCameraPosition(
          CameraPosition(target: target, zoom: 17),
        ),
      );
    } catch (_) {
      if (programmatic) {
        _suppressCameraIdle = false;
        _suppressFormCollapse = false;
      }
    }
  }

  @override
  void didPopNext() {
    if (!mounted) return;
    if (widget.embeddedInDashboard && _step > 1) {
      _resetReservationFlow();
    }
    _restoreMapCamera();
  }

  /// Réinitialise le flux après annulation ou retour au dashboard.
  void _resetReservationFlow() {
    _geocodeDebounce?.cancel();
    _routeDebounce?.cancel();
    _formReappearTimer?.cancel();
    _stopPickupRefinement();
    _destinationController.clear();
    _pickupController.text =
        _pickupFromMyPosition ? 'Ma position' : _pickupAddress;
    setState(() {
      _step = 1;
      _isSubmitting = false;
      _formCollapsed = false;
      _destinationAddress = '';
      _destinationLocation = null;
      _destinationCoordsLocked = false;
      _destinationSuggestions = [];
      _showDestinationSuggestions = false;
      _pickupSuggestions = [];
      _showPickupSuggestions = false;
      _estimatedPrice = null;
      _priceQuoteLocked = false;
      _quotedRouteKey = null;
      _routePolylines = {};
      _cachedRoutePickup = null;
      _cachedRouteDest = null;
      if (_pickupLocation != null) {
        _centerDestination = _sanitizeCenter(_pickupLocation!);
      }
    });
    _moveMapTo(_centerDestination, programmatic: true);
  }

  /// Recentre la carte au retour d'une autre page (recharge, annulation, etc.)
  Future<void> _restoreMapCamera() async {
    if (_destinationLocation != null) {
      _moveMapTo(_destinationLocation!, programmatic: true);
    } else if (_pickupLocation != null) {
      _moveMapTo(_pickupLocation!, programmatic: true);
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
      if (!mounted || !_pickupFromMyPosition) return false;
      // Raffinement silencieux : met à jour le point bleu sans bouger la carte ni la recherche.
      setState(() {
        _pickupLocation = latLng;
      });
      if (_destinationCoordsLocked ||
          _destinationController.text.trim().isNotEmpty) {
        _scheduleRoutePolyline();
      }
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
        _pickupCoordsLocked = false;
        _pickupLocation = latLng;
        _pickupAddress = addr;
        _pickupController.text = addr;
        _showPickupSuggestions = false;
        _isMyPositionLoading = false;
        _invalidatePriceQuote();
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
    final validationError = _addressValidationError();
    if (validationError != null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(validationError),
            backgroundColor: AppTheme.errorRed,
          ),
        );
      }
      return;
    }
    final geometryError = _validateTripGeometry();
    if (geometryError != null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(geometryError),
            backgroundColor: AppTheme.errorRed,
          ),
        );
      }
      return;
    }
    if (!mounted) return;

    _stopPickupRefinement();
    setState(() {
      _showDestinationSuggestions = false;
      _showPickupSuggestions = false;
      _isCalculatingRoute = true;
      _estimationError = null;
    });
    try {
      await _calculateRouteAndPrice(forceRecalculatePrice: true);
    } finally {
      if (mounted) {
        setState(() {
          _isCalculatingRoute = false;
          _step = 2;
        });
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
    await _loadRoutePolyline();
    if (!mounted) return;
    setState(() => _step = 3);
  }

  Future<void> _goToStep4() async {
    await _loadRoutePolyline();
    if (!mounted) return;
    setState(() => _step = 4);
  }

  String _currentQuoteKey() {
    if (_pickupLocation == null || _destinationLocation == null) return '';
    final p = _pickupLocation!;
    final d = _destinationLocation!;
    return '${p.latitude},${p.longitude}|${d.latitude},${d.longitude}|$_taxiCategory';
  }

  void _lockPriceQuote() {
    _priceQuoteLocked = true;
    _quotedRouteKey = _currentQuoteKey();
    _quotedRideDateTime ??= DateTime.now();
  }

  Future<void> _calculateRouteAndPrice({bool forceRecalculatePrice = false}) async {
    if (!_canProceedToStep2) return;
    if (!mounted) return;
    if (_pickupLocation == null || _destinationLocation == null) return;

    final quoteKey = _currentQuoteKey();
    if (_priceQuoteLocked &&
        !forceRecalculatePrice &&
        _quotedRouteKey == quoteKey) {
      return;
    }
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
      final routePoints = RouteService.displayPolyline(result);
      if (routePoints != null && mounted) {
        setState(() {
          _routePolylines = {
            Polyline(
              polylineId: const PolylineId('pickup-destination'),
              points: routePoints,
              width: _isWeakConnection ? 4 : 5,
              color: AppTheme.primaryOrange,
              geodesic: true,
            ),
          };
          _cachedRoutePickup = _pickupLocation;
          _cachedRouteDest = _destinationLocation;
        });
      }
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
      if (forceRecalculatePrice) {
        _quotedRideDateTime = DateTime.now();
      }
      final priceResult = await PricingService.calculatePrice(
        distanceKm: distanceKm,
        durationMinutes: durationMinutes,
        serviceCategory: _taxiCategory,
        rideMode: 'solo',
        rideDateTime: _quotedRideDateTime ?? DateTime.now(),
        isAirportTrip: PricingService.isAirportRideFromAddresses(
          pickupAddress: _pickupAddress,
          destinationAddress: _destinationAddress,
        ),
      );
      if (mounted) {
        setState(() {
          _lastPriceResult = priceResult;
          _estimatedPrice = priceResult.finalPrice;
          _estimatedDistance = distanceKm;
          _estimatedDuration = durationMinutes;
          _estimationError = null;
        });
        _lockPriceQuote();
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
      final outstanding =
          await ClientOutstandingService.getOutstandingAmount(effectiveClientId);
      final price = _estimatedPrice ?? 0.0;
      final totalDue = price + outstanding;
      if (_paymentTiming == 'now' && balance < totalDue) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                outstanding > 0
                    ? 'Solde insuffisant (${balance.toStringAsFixed(0)} F). Course ${price.toStringAsFixed(0)} F + régularisation ${outstanding.toStringAsFixed(0)} F = ${totalDue.toStringAsFixed(0)} F.'
                    : 'Solde insuffisant. Vous avez ${balance.toStringAsFixed(0)} FCFA, ${totalDue.toStringAsFixed(0)} F requis.',
              ),
              backgroundColor: AppTheme.errorRed,
            ),
          );
        }
        return;
      }
      if (_paymentTiming == 'after' && balance < totalDue) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                outstanding > 0
                    ? 'À la fin de course, le portefeuille devra couvrir ${totalDue.toStringAsFixed(0)} F (dont ${outstanding.toStringAsFixed(0)} F à régulariser). Solde actuel : ${balance.toStringAsFixed(0)} F.'
                    : 'À la fin de course, prévoyez ${totalDue.toStringAsFixed(0)} F sur le portefeuille (solde : ${balance.toStringAsFixed(0)} F).',
              ),
              backgroundColor: AppTheme.primaryOrange,
            ),
          );
        }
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

    List<List<double>>? routeCoordinates;
    if (_routePolylines.isNotEmpty) {
      routeCoordinates = RouteService.latLngListToStorage(
        _routePolylines.first.points,
      );
    }
    if (routeCoordinates == null &&
        _pickupLocation != null &&
        _destinationLocation != null) {
      final routeResult = await RouteService.calculateRoute(
        startLat: _pickupLocation!.latitude,
        startLng: _pickupLocation!.longitude,
        endLat: _destinationLocation!.latitude,
        endLng: _destinationLocation!.longitude,
      );
      routeCoordinates = RouteService.coordinatesForStorage(routeResult);
    }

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
      rideMode: 'solo',
      seatsRequested: 1,
      paymentMethod: _paymentMethod,
      paymentTiming: _paymentTiming,
      estimatedPrice: _estimatedPrice,
      quotedPrice: _estimatedPrice,
      lockedPrice: _estimatedPrice,
      priceQuoteSnapshot: _lastPriceResult != null
          ? LockedPriceHelper.snapshotFromPriceResult(_lastPriceResult!)
          : null,
      estimatedDistance: _estimatedDistance,
      estimatedDuration: _estimatedDuration,
      routeCoordinates: routeCoordinates,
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

    final pickupAddr = _pickupController.text.trim().isEmpty
        ? _pickupAddress
        : _pickupController.text.trim();
    final destAddr = _destinationController.text.trim().isEmpty
        ? _destinationAddress
        : _destinationController.text.trim();
    if (_pickupLocation != null) {
      unawaited(FrequentPlacesService.recordVisit(
        address: pickupAddr,
        latitude: _pickupLocation!.latitude,
        longitude: _pickupLocation!.longitude,
      ));
    }
    if (_destinationLocation != null) {
      unawaited(FrequentPlacesService.recordVisit(
        address: destAddr,
        latitude: _destinationLocation!.latitude,
        longitude: _destinationLocation!.longitude,
      ));
    }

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
                  ? 'Ir ma koy no?'
                  : _step == 3
                      ? 'Confirmation du trajet'
                      : 'Confirmation de commande',
          style: GoogleFonts.poppins(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: titleColor,
          ),
        ),
        actions: [
          if (_step == 1) ...[
            if (widget.onFavoritesPressed != null)
              IconButton(
                icon: Icon(Icons.favorite_border, color: appBarFg),
                tooltip: 'Mes favoris',
                onPressed: () {
                  HapticFeedbackHelper.light();
                  widget.onFavoritesPressed!();
                },
              ),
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
              ? _buildStep2Refonte()
              : _step == 3
                  ? _buildStep3RouteConfirmation()
                  : _buildStep4FinalConfirmation(),
    );
  }

  Widget _buildStep1() {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final sheetBg = isDark ? AppTheme.darkSurfaceContainer : Colors.white;
    final cardBg = isDark ? AppTheme.darkCard : Colors.white;
    final secondaryColor =
        isDark ? AppTheme.darkTextSecondary : AppTheme.grey600;

    // Carte et panneau de recherche séparés (pas de superposition) :
    // sur le web, la couche HTML Google Maps capte les clics à travers les widgets Flutter.
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: Stack(
            fit: StackFit.expand,
            children: [
              GoogleMap(
                key: ValueKey('reservation_map_step1_$_mapRetryKey'),
                initialCameraPosition: CameraPosition(
                  target: _centerDestination,
                  zoom: 13.0,
                ),
                markers: _buildStep1Markers(),
                circles: _buildStep1LocationCircles(),
                polylines: _routePolylines,
                minMaxZoomPreference: const MinMaxZoomPreference(10, 19),
                cameraTargetBounds: CameraTargetBounds(MapBounds.niamey),
                myLocationEnabled:
                    _isMyLocationLayerEnabled && !kIsWeb,
                myLocationButtonEnabled: false,
                zoomControlsEnabled: false,
                zoomGesturesEnabled: true,
                scrollGesturesEnabled: true,
                tiltGesturesEnabled: false,
                rotateGesturesEnabled: false,
                mapType: MapType.normal,
                mapToolbarEnabled: false,
                style: isDark
                    ? GoogleMapsConfig.mapStyleDark
                    : (_isWeakConnection
                        ? GoogleMapsConfig.mapStyleEconomy
                        : null),
                onMapCreated: (ctrl) {
                  if (!_mapCompleter.isCompleted) {
                    _mapCompleter.complete(ctrl);
                  }
                  if (mounted) {
                    setState(() {
                      _mapReady = true;
                      _mapLoadTimedOut = false;
                    });
                  }
                  _webMapTimeout?.cancel();
                },
                onTap: _onMapTap,
                onCameraMoveStarted: _onCameraMoveStarted,
                onCameraMove: _onCameraMove,
                onCameraIdle: _onCameraIdle,
              ),
              if (widget.embeddedInDashboard)
                const Positioned(
                  top: 8,
                  left: 0,
                  right: 0,
                  child: FrequentPlaceSuggestionBanner(),
                ),
              if (!_mapReady)
                Positioned.fill(
                  child: Container(
                    color: theme.colorScheme.surfaceContainerLow,
                    child: Center(
                      child: _mapLoadTimedOut
                          ? Padding(
                              padding: const EdgeInsets.all(24),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.map_outlined,
                                      size: 40, color: secondaryColor),
                                  const SizedBox(height: 12),
                                  Text(
                                    'Carte indisponible',
                                    style: GoogleFonts.poppins(
                                      fontWeight: FontWeight.w600,
                                      color: theme.colorScheme.onSurface,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    'Vérifiez votre connexion ou réessayez.',
                                    textAlign: TextAlign.center,
                                    style: GoogleFonts.poppins(
                                      fontSize: 12,
                                      color: secondaryColor,
                                    ),
                                  ),
                                  const SizedBox(height: 16),
                                  OutlinedButton.icon(
                                    onPressed: _retryMapLoad,
                                    icon: const Icon(Icons.refresh_rounded),
                                    label: const Text('Réessayer'),
                                  ),
                                ],
                              ),
                            )
                          : const CircularProgressIndicator(
                              color: AppTheme.primaryOrange,
                            ),
                    ),
                  ),
                ),
              Positioned(
                left: 12,
                top: widget.embeddedInDashboard ? 52 : 12,
                child: Material(
                  elevation: 2,
                  borderRadius: BorderRadius.circular(10),
                  color: cardBg.withValues(alpha: 0.94),
                  child: Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: const BoxDecoration(
                            color: Color(0xFF2196F3),
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          'Départ',
                          style: GoogleFonts.poppins(
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                            color: secondaryColor,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Icon(Icons.arrow_forward_rounded,
                            size: 12, color: secondaryColor),
                        const SizedBox(width: 6),
                        Icon(Icons.place_rounded,
                            size: 14, color: AppTheme.accentGold),
                        const SizedBox(width: 4),
                        Text(
                          'Destination',
                          style: GoogleFonts.poppins(
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                            color: secondaryColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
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
                          decoration: const BoxDecoration(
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
                right: 12,
                bottom: 12,
                child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Material(
                        elevation: 2,
                        borderRadius: BorderRadius.circular(8),
                        color: cardBg,
                        child: InkWell(
                          onTap: () {
                            HapticFeedbackHelper.light();
                            _centerOnMyLocationOnly();
                          },
                          borderRadius: BorderRadius.circular(8),
                          child: SizedBox(
                            width: 36,
                            height: 36,
                            child: Icon(
                              Icons.my_location_rounded,
                              color: AppTheme.primaryOrange,
                              size: 20,
                            ),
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
                            final target =
                                _lastCameraTarget ?? _centerDestination;
                            final nextZoom =
                                ((_lastCameraZoom ?? 13.0) + 1).clamp(10.0, 19.0);
                            ctrl.animateCamera(
                              CameraUpdate.newCameraPosition(
                                CameraPosition(target: target, zoom: nextZoom),
                              ),
                            );
                          },
                          borderRadius: BorderRadius.circular(8),
                          child: SizedBox(
                            width: 36,
                            height: 36,
                            child: Icon(
                              Icons.add,
                              color: theme.colorScheme.onSurface,
                              size: 22,
                            ),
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
                            final target =
                                _lastCameraTarget ?? _centerDestination;
                            final nextZoom =
                                ((_lastCameraZoom ?? 13.0) - 1).clamp(10.0, 19.0);
                            ctrl.animateCamera(
                              CameraUpdate.newCameraPosition(
                                CameraPosition(target: target, zoom: nextZoom),
                              ),
                            );
                          },
                          borderRadius: BorderRadius.circular(8),
                          child: SizedBox(
                            width: 36,
                            height: 36,
                            child: Icon(
                              Icons.remove,
                              color: theme.colorScheme.onSurface,
                              size: 22,
                            ),
                          ),
                        ),
                      ),
                    ],
                ),
              ),
            ],
          ),
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: Container(
            width: double.infinity,
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(context).height *
                  (_formCollapsed ? 0.32 : 0.55),
            ),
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
            child: Material(
              color: sheetBg,
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(20)),
              clipBehavior: Clip.antiAlias,
              elevation: isDark ? 0 : 6,
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 280),
                switchInCurve: Curves.easeOutCubic,
                switchOutCurve: Curves.easeInCubic,
                child: _formCollapsed
                    ? KeyedSubtree(
                        key: const ValueKey('collapsed'),
                        child: _buildCollapsedForm(),
                      )
                    : KeyedSubtree(
                        key: const ValueKey('expanded'),
                        child: SingleChildScrollView(
                          keyboardDismissBehavior:
                              ScrollViewKeyboardDismissBehavior.onDrag,
                          child: _buildExpandedForm(),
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
    final walletWarning = _buildWalletEarlyWarning();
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
                if (_savedPlaces.isNotEmpty ||
                    _frequentPlaceSuggestion != null ||
                    _recentSearches.isNotEmpty) ...[
                  Padding(
                    padding: EdgeInsets.fromLTRB(hp, sp * 0.75, hp, 0),
                    child: ReservationQuickPlacesRow(
                      savedPlaces: _savedPlaces,
                      frequentPlace: _frequentPlaceSuggestion,
                      recentSearches: _recentSearches,
                      onSelect: _applyQuickPlaceSelection,
                    ),
                  ),
                ],
                Padding(
                  padding: EdgeInsets.fromLTRB(hp, 4, hp * 0.5, 4),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      SizedBox(
                        width: iconSize + 2,
                        child: Center(
                          child: _buildAddressFieldStatus(
                            isLocked: _isPickupExplicitlyChosen,
                          ),
                        ),
                      ),
                      SizedBox(width: sp),
                      Expanded(
                        child: TextField(
                          controller: _pickupController,
                          focusNode: _pickupFocusNode,
                          onTap: _onPickupFieldTap,
                          onChanged: (v) {
                            if (v.trim() != _pickupAddress.trim()) {
                              setState(() {
                                _pickupCoordsLocked = false;
                                _pickupFromMyPosition = false;
                                _invalidatePriceQuote();
                              });
                            }
                            _searchPickup(v);
                          },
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
                            : Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Text(
                                    'Ma position',
                                    style: GoogleFonts.poppins(
                                      fontSize: bodySize,
                                      fontWeight: FontWeight.w600,
                                      color: AppTheme.primaryOrange,
                                    ),
                                  ),
                                  if (_pickupFromMyPosition &&
                                      _lastPickupAccuracy != null)
                                    Text(
                                      '±${_lastPickupAccuracy!.round()} m',
                                      style: GoogleFonts.poppins(
                                        fontSize: 9,
                                        fontWeight: FontWeight.w500,
                                        color: AppTheme.grey600,
                                      ),
                                    ),
                                ],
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
                          child: _buildAddressFieldStatus(
                            isLocked: _isDestinationExplicitlyChosen,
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
                            if (v.trim() != _destinationAddress.trim()) {
                              setState(() {
                                _destinationCoordsLocked = false;
                                _invalidatePriceQuote();
                              });
                              _searchDestination(v);
                            }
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
          if (_canProceedToStep2) ...[
            SizedBox(height: sp),
            ReservationQuotePreviewCard(
              pickupLabel: _pickupFromMyPosition
                  ? 'Ma position'
                  : (_pickupAddress.isNotEmpty
                      ? _pickupAddress
                      : 'Départ'),
              destinationLabel: _destinationAddress.isNotEmpty
                  ? _destinationAddress
                  : 'Destination',
              distanceKm: _previewDistanceKm,
              durationMin: _previewDurationMin,
              estimatedPrice: _previewEstimatedPrice,
              isLoading: _isLoadingQuotePreview,
            ),
            if (walletWarning != null) walletWarning,
          ],
          SizedBox(height: sp),
          Text(
            _continueHelperText(),
            textAlign: TextAlign.center,
            style: GoogleFonts.poppins(
              fontSize: 11,
              color: _canProceedToStep2
                  ? AppTheme.primaryGreen
                  : AppTheme.primaryOrange,
              height: 1.3,
            ),
          ),
          SizedBox(height: sp * 0.75),
          SizedBox(
            height: ResponsiveHelper.primaryButtonHeight(context),
            width: double.infinity,
            child: ElevatedButton(
              onPressed: (_isLoadingAddress ||
                      _isCalculatingRoute ||
                      !_canProceedToStep2)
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
                          serviceType: 'SIMPLE',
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
                          serviceType: 'STANDARD',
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
                          serviceType: 'VIP',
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
                  if (_outstandingAmount > 0) ...[
                    SizedBox(height: sp * 0.8),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppTheme.primaryOrange.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: AppTheme.primaryOrange.withOpacity(0.35),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Montants à régulariser',
                            style: GoogleFonts.poppins(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.primaryOrange,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${_outstandingAmount.toStringAsFixed(0)} FCFA seront ajoutés à la facture de cette course (annulation précédente).',
                            style: GoogleFonts.poppins(
                              fontSize: 12,
                              color: sectionTitleColor,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  SizedBox(height: sp * 1.2),
                  Text(
                    'Quand payer ?',
                    style: GoogleFonts.poppins(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: sectionTitleColor,
                    ),
                  ),
                  SizedBox(height: sp * 0.6),
                  _buildPaymentTimingChip(
                    value: 'after',
                    title: 'À la fin de la course',
                    subtitle: 'Paiement au chauffeur ou portefeuille en fin de trajet',
                    selected: _paymentTiming == 'after',
                    cardBg: cardBg,
                    borderColor: borderColor,
                  ),
                  SizedBox(height: sp * 0.5),
                  _buildPaymentTimingChip(
                    value: 'now',
                    title: 'Payer maintenant',
                    subtitle: _paymentMethod == 'wallet'
                        ? 'Débit portefeuille dès la confirmation'
                        : 'Enregistrement du paiement à la réservation',
                    selected: _paymentTiming == 'now',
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
    required String serviceType,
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
              child: DrebaVehicleImage(
                serviceType: serviceType,
                width: 42,
                height: 42,
                fallbackColor: accentColor,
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

  Widget _buildPaymentTimingChip({
    required String value,
    required String title,
    required String subtitle,
    required bool selected,
    required Color cardBg,
    required Color borderColor,
  }) {
    return InkWell(
      onTap: () {
        if (_paymentTiming == value) return;
        HapticFeedbackHelper.selection();
        setState(() => _paymentTiming = value);
      },
      borderRadius: BorderRadius.circular(12),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: selected
              ? AppTheme.primaryOrange.withOpacity(0.12)
              : cardBg,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected ? AppTheme.primaryOrange : borderColor,
            width: selected ? 2 : 1,
          ),
        ),
        child: Row(
          children: [
            Icon(
              value == 'now'
                  ? Icons.flash_on_rounded
                  : Icons.schedule_rounded,
              color: selected ? AppTheme.primaryOrange : AppTheme.grey600,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: GoogleFonts.poppins(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    subtitle,
                    style: GoogleFonts.poppins(
                      fontSize: 11,
                      color: AppTheme.grey600,
                    ),
                  ),
                ],
              ),
            ),
            if (selected)
              const Icon(Icons.check_circle, color: AppTheme.primaryOrange),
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
          child: _buildConfirmationTripMap(),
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
                  if (_rideFor == 'other') ...[
                    SizedBox(height: sp),
                    _buildStep3PassengerBubbles(),
                    SizedBox(height: sp * 1.2),
                  ] else
                    SizedBox(height: sp),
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
                child: _buildConfirmationTripMap(),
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
                    markerLabel: MapUberStyleHelper.pickupLabel,
                    markerColor: MapUberStyleHelper.pickupPinColor,
                    title: 'Départ',
                    value: pickupText.isEmpty ? 'Non défini' : pickupText,
                    borderColor: borderColor,
                    cardBg: cardBg,
                  ),
                  SizedBox(height: sp * 0.8),
                  _step4RouteTile(
                    markerLabel: MapUberStyleHelper.destinationLabel,
                    markerColor: MapUberStyleHelper.destinationPinColor,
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
                          icon: Icons.payments_outlined,
                          label: 'Paiement',
                          value: _paymentMethod == 'wallet'
                              ? 'Portefeuille'
                              : _paymentMethod == 'cash'
                                  ? 'Espèces'
                                  : _paymentMethod,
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
            ReservationQuickPlacesRow(
              savedPlaces: _savedPlaces,
              frequentPlace: _frequentPlaceSuggestion,
              recentSearches: _recentSearches,
              onSelect: _applyQuickPlaceSelection,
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
                                '${_paymentMethod.toUpperCase()} • ${_paymentTiming == 'now' ? 'Payer maintenant' : 'À la fin'}',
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

  Widget _buildConfirmationTripMap() {
    final routePoints = _routePolylines.isNotEmpty
        ? _routePolylines.first.points
        : null;
    return ModernMapWidget(
      key: const ValueKey('reservation_confirmation_map'),
      pickupLocation: _pickupLocation,
      destinationLocation: _destinationLocation,
      polylines: _routePolylines.isNotEmpty ? _routePolylines.toList() : null,
      routePointsForAnimation: routePoints,
      show3DEffect: false,
      showMyLocationButton: false,
      showZoomControls: false,
      scrollGesturesEnabled: false,
      zoomGesturesEnabled: false,
      animatePulse: false,
    );
  }

  Widget _buildStep3PassengerBubbles() {
    final name = _passengerNameController.text.trim();
    if (name.isEmpty) return const SizedBox.shrink();
    final initial =
        name.isNotEmpty ? name.substring(0, 1).toUpperCase() : '?';
    return Row(
      children: [
        CircleAvatar(
          radius: 16,
          backgroundColor: AppTheme.primaryOrange.withOpacity(0.25),
          child: Text(
            initial,
            style: GoogleFonts.poppins(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: AppTheme.primaryBlack,
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            'Course pour $name',
            style: GoogleFonts.poppins(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: AppTheme.grey700,
            ),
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
