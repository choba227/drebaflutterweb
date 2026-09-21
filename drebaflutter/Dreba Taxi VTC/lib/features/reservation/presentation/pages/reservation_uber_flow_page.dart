import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart' show Factory, debugPrint, kIsWeb;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_contacts/flutter_contacts.dart';
import 'package:geolocator/geolocator.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';

import '../../../../core/config/google_maps_config.dart';
import '../../../../core/constants/map_bounds.dart';
import '../../../../core/routing/route_observer.dart';
import '../../../../core/models/booking_model.dart';
import '../../../../core/models/client_wallet_snapshot.dart';
import '../../../../core/services/address_search_service.dart';
import '../../../../core/services/address_voice_input_service.dart';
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
import '../../../../core/widgets/outstanding_regularization_banner.dart';
import '../../../../core/utils/app_navigation_helper.dart';
import '../../../../core/utils/booking_publication_draft_store.dart';
import '../../../../core/utils/firestore_error_helper.dart';
import '../../../../core/utils/haptic_feedback_helper.dart';
import '../../../../core/widgets/map_overlay_interceptor.dart';
import '../../../../core/widgets/modern_map_widget.dart';
import '../../../../core/utils/map_uber_style_helper.dart';
import '../../../../core/widgets/theme_shortcut_button.dart';
import '../../../../core/services/frequent_places_service.dart';
import '../../../client/presentation/widgets/frequent_place_suggestion_banner.dart';
import '../../../client/presentation/widgets/home_work_shortcut_chips.dart';
import '../../../../core/utils/responsive_helper.dart';
import '../widgets/address_capture_copy.dart';
import '../widgets/address_voice_mic_button.dart';

const String _kAddressPickupRoute = 'pickup';
const String _kAddressDestinationRoute = 'destination';

/// Arena Flutter : 1 doigt = pan carte, même sous Navigator / IndexedStack.
final Set<Factory<OneSequenceGestureRecognizer>> _kStep1MapGestures =
    <Factory<OneSequenceGestureRecognizer>>{
      Factory<PanGestureRecognizer>(() => PanGestureRecognizer()),
      Factory<ScaleGestureRecognizer>(() => ScaleGestureRecognizer()),
      Factory<TapGestureRecognizer>(() => TapGestureRecognizer()),
    };

/// Flux de réservation style Uber / Bolt :
/// page pickup et page destination distinctes (Navigator imbriqué, une seule
/// GoogleMap), liées par le brouillon — le retour pickup restaure les données
/// confirmées. Puis étape 2 (« Ir ma koy no? ») et étape 3 (confirmation).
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

  /// Compteur non lus pour le badge de la cloche (dashboard embarqué).
  final int notificationUnreadCount;

  /// Appelé au clic sur favoris dans l'AppBar quand embedded.
  final VoidCallback? onFavoritesPressed;

  /// Appelé au clic sur le raccourci Historique objets perdus.
  final VoidCallback? onLostItemsHistoryPressed;

  /// Appelé au clic sur déconnexion dans l'AppBar quand embedded.
  final VoidCallback? onLogoutPressed;

  /// Photo de profil (header embarqué).
  final String? profilePhotoUrl;

  /// Nom de famille pour le salut du header étape 1 (« Salut Dupont »).
  final String? userLastName;

  /// Appelé au clic sur le bouton profil dans l'AppBar quand embedded.
  final VoidCallback? onProfilePressed;

  const ReservationUberFlowPage({
    super.key,
    this.initialPlace,
    this.asPickup = true,
    this.embeddedInDashboard = false,
    this.initialPickup,
    this.initialDestination,
    this.onNotificationsPressed,
    this.notificationUnreadCount = 0,
    this.onFavoritesPressed,
    this.onLostItemsHistoryPressed,
    this.onLogoutPressed,
    this.profilePhotoUrl,
    this.userLastName,
    this.onProfilePressed,
  });

  @override
  State<ReservationUberFlowPage> createState() =>
      _ReservationUberFlowPageState();
}

class _ReservationUberFlowPageState extends State<ReservationUberFlowPage>
    with RouteAware {
  final _firestore = FirestoreService();
  final _destinationController = TextEditingController();
  final _pickupController = TextEditingController();
  final _destinationFocusNode = FocusNode();
  final _pickupFocusNode = FocusNode();

  static const LatLng _defaultMapCenter = LatLng(13.5127, 2.1124);

  int _step = 1;
  Timer? _mapUnderlayTimer;

  /// Garde la carte visible sous l’anim 1→2 (évite un flash / double GoogleMap).
  bool _keepMapUnderlay = true;
  static const Duration _stepTransitionDuration = Duration(milliseconds: 320);

  /// Sous-étape de l'accueil : prise en charge d'abord, puis destination.
  AddressCapturePhase _addressPhase = AddressCapturePhase.pickup;
  final AddressVoiceInputService _voiceInput = AddressVoiceInputService();
  bool _isVoiceListening = false;

  String? _clientPhone;
  String? _clientPhoneE164;

  /// ID client Firestore (uid pour Google/email, phone8 pour connexion téléphone).
  String? _clientId;
  String _clientName = '';

  /// Sheets indépendants : pickup et destination ne partagent pas l'état replié.
  /// ValueNotifier : ouvrir / replier SANS setState parent, donc SANS resize Maps.
  /// true = rétracté ; ne s'ouvre que si l'utilisateur tape le modal.
  final ValueNotifier<bool> _pickupSheetCollapsed = ValueNotifier<bool>(true);
  final ValueNotifier<bool> _destSheetCollapsed = ValueNotifier<bool>(false);
  Timer? _formReappearTimer;

  final GlobalKey<NavigatorState> _addressNavKey = GlobalKey<NavigatorState>();
  late final _AddressNavObserver _addressNavObserver;
  bool _suppressAddressNavRestore = false;
  bool _restoringPickupPage = false;

  // Étape 1 : carte + repère destination
  Completer<GoogleMapController> _mapCompleter = Completer();
  GoogleMapController? _mapController;
  int _mapEpoch = 0;
  int _confirmationMapEpoch = 0;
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
  StreamSubscription<Position>? _pickupPositionSub;
  DateTime? _pickupWatchStartedAt;
  bool _pickupHasFreshFix = false;

  /// Filet si le stream GPS n'émet pas : quelques fixes booking.
  static int get _maxPickupRefinements => kIsWeb ? 8 : 10;
  int _pickupRefinementCount = 0;

  /// Cible idéale : ≤ 8 m ; bande acceptable 5–20 m (skill précision).
  static const double _goodAccuracyMeters = LocationService.goodAccuracyMeters;
  static const double _acceptableAccuracyMeters =
      LocationService.acceptableAccuracyMeters;
  String _rideFor = 'me';
  final _passengerNameController = TextEditingController();
  final _passengerPhoneController = TextEditingController();

  // Options et confirmation (étape 3)
  String _taxiCategory = 'simple'; // simple, standard, vip
  String _paymentMethod = 'wallet';
  String _paymentTiming = 'after';
  double? _estimatedPrice;
  RidePriceResult? _lastPriceResult;
  double? _estimatedDistance;
  int? _estimatedDuration;
  final Map<String, int?> _categoryEtaMinutes = {};
  final Map<String, double?> _categoryPrices = {};
  bool _isLoadingCategoryEstimates = false;
  static const Map<String, String> _categoryServiceTypes = {
    'simple': 'SIMPLE',
    'standard': 'STANDARD',
    'vip': 'VIP',
  };
  double? _walletBalance;
  double _outstandingAmount = 0;
  bool _isLoadingWalletBalance = false;
  bool _isSubmitting = false;
  bool _isCalculatingRoute = false;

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
  StreamSubscription<ClientWalletSnapshot>? _walletSubscription;

  /// Évite de géocoder / déplacer la destination lors d'un recentrage programmé (GPS, retour page).
  bool _suppressCameraIdle = false;

  /// Ignore les événements caméra résiduels après le recentrage pickup → destination.
  bool _addressPhaseTransitioning = false;
  DateTime? _ignoreUserCameraUntil;

  bool _userIsPanningMap = false;
  bool _isAnimatingCamera = false;

  /// L'utilisateur a déplacé la carte manuellement — ne plus recentrer sur le GPS.
  bool _hasUserManuallyMovedMap = false;
  bool _initialPickupCenterDone = false;

  /// Départ validé par « Confirmer ». Figé hors de la page pickup (GPS, dest).
  bool _pickupConfirmed = false;
  bool _destinationPageOpen = false;
  CameraPosition? _pickupCameraSnapshot;
  bool _pickupMapMovedSnapshot = false;
  final GlobalKey<_CenterMapDropPinState> _centerPinKey =
      GlobalKey<_CenterMapDropPinState>();

  ModalRoute<void>? _currentRoute;

  /// Évite le reset du flux quand une bottom sheet (édition confirmation) se ferme.
  /// `didPopNext` est aussi appelé pour les modales — sans ce garde-fou, l'étape 3
  /// retombait à l'accueil.
  bool _suppressReservationResetOnNextPop = false;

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
    _addressNavObserver = _AddressNavObserver(
      onDestinationPopped: () {
        if (_suppressAddressNavRestore || _step != 1) return;
        unawaited(_restorePickupPage());
      },
    );
    MapUberStyleHelper.preload();
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _loadSessionAndLocation(),
    );
    _applyInitialPlace();
    _applyInitialPickup();
    _applyInitialDestination();
    _initConnectivity();
  }

  Future<void> _initConnectivity() async {
    _updateConnectionState(await Connectivity().checkConnectivity());
    _connectivitySubscription = Connectivity().onConnectivityChanged.listen(
      _updateConnectionState,
    );
  }

  void _updateConnectionState(List<ConnectivityResult> results) {
    // Faible = pas de connexion internet (none, ou aucun type utilisable).
    // WiFi, mobile, ethernet, VPN = connexion OK (pas faible).
    final hasUsableConnection = results.any(
      (r) =>
          r == ConnectivityResult.wifi ||
          r == ConnectivityResult.mobile ||
          r == ConnectivityResult.ethernet ||
          r == ConnectivityResult.vpn,
    );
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

  bool get _isPickupPhase =>
      _step == 1 && _addressPhase == AddressCapturePhase.pickup;

  bool get _isDestinationPhase =>
      _step == 1 && _addressPhase == AddressCapturePhase.destination;

  ValueNotifier<bool> get _activeSheetCollapsed =>
      _addressPhase == AddressCapturePhase.destination
      ? _destSheetCollapsed
      : _pickupSheetCollapsed;

  ValueNotifier<bool> _sheetCollapsedFor(AddressCapturePhase phase) =>
      phase == AddressCapturePhase.destination
      ? _destSheetCollapsed
      : _pickupSheetCollapsed;

  void _invalidatePickupConfirmation() {
    _pickupConfirmed = false;
  }

  bool get _isAddressFieldFocused => _isPickupPhase
      ? _pickupFocusNode.hasFocus
      : _destinationFocusNode.hasFocus;

  bool get _canProceedFromPickup => _isPickupExplicitlyChosen;

  static const double _pickupMapZoom = 18.0;
  static const double _destinationMapZoom = 17.0;

  LatLng _sanitizeCenter(LatLng point) {
    if (MapBounds.containsPosition(point)) return point;
    return _defaultMapCenter;
  }

  /// Départ choisi explicitement : « Ma position » (GPS) ou suggestion verrouillée.
  bool get _isPickupExplicitlyChosen =>
      _pickupLocation != null && (_pickupFromMyPosition || _pickupCoordsLocked);

  /// Destination choisie explicitement : suggestion, validation champ, ou carte.
  bool get _isDestinationExplicitlyChosen =>
      _destinationLocation != null && _destinationCoordsLocked;

  bool get _canProceedToStep2 =>
      _isPickupExplicitlyChosen &&
      _isDestinationExplicitlyChosen &&
      !_isPickupSameAsDestination;

  void _invalidatePriceQuote() {
    _estimatedPrice = null;
    _lastPriceResult = null;
    _estimatedDistance = null;
    _estimatedDuration = null;
    _priceQuoteLocked = false;
    _quotedRouteKey = null;
    _categoryEtaMinutes.clear();
    _categoryPrices.clear();
  }

  bool get _isPickupSameAsDestination {
    final pickup = _pickupLocation;
    final dest = _destinationLocation;
    if (pickup == null || dest == null) return false;
    return LocationService.calculateDistance(
          pickup.latitude,
          pickup.longitude,
          dest.latitude,
          dest.longitude,
        ) <
        40;
  }

  String? _addressValidationError() {
    if (!_isPickupExplicitlyChosen) {
      return 'Choisissez un point de départ dans les suggestions ou utilisez « Ma position ».';
    }
    if (!_isDestinationExplicitlyChosen) {
      return 'Choisissez une destination dans les suggestions ou placez le repère sur la carte.';
    }
    if (_isPickupSameAsDestination) {
      return 'Choisissez une destination différente du point de départ.';
    }
    return null;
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
      _pickupConfirmed = true;
      _destinationPageOpen = true;
      _addressPhase = AddressCapturePhase.destination;
      _destSheetCollapsed.value = false;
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
      _keepMapUnderlay = false;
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
      _pickupConfirmed = true;
      _destinationPageOpen = true;
      _addressPhase = AddressCapturePhase.destination;
    } else {
      _centerDestination = _sanitizeCenter(point);
      _destinationAddress = place.address;
      _destinationController.text = place.address;
      _destinationLocation = point;
      _destinationCoordsLocked = true;
      _destinationPageOpen = true;
      _addressPhase = AddressCapturePhase.destination;
    }
    _destSheetCollapsed.value = false;
    setState(() {});
    _scheduleRoutePolyline();
  }

  void _applyShortcutPlace(SavedPlace place) {
    final point = LatLng(place.latitude, place.longitude);
    if (_isPickupPhase) {
      _stopPickupRefinement();
      _invalidatePickupConfirmation();
      _pickupFromMyPosition = false;
      _pickupAddress = place.address;
      _pickupController.text = place.address;
      _pickupLocation = point;
      _pickupCoordsLocked = true;
      _pickupSuggestions = [];
      _showPickupSuggestions = false;
      _centerDestination = _sanitizeCenter(point);
      _hasUserManuallyMovedMap = true;
      _invalidatePriceQuote();
      setState(() {});
      _moveMapTo(_centerDestination, programmatic: true);
      return;
    }
    _centerDestination = _sanitizeCenter(point);
    _destinationAddress = place.address;
    _destinationController.text = place.address;
    _destinationLocation = point;
    _destinationCoordsLocked = true;
    _invalidatePriceQuote();
    setState(() {});
    _moveMapTo(_centerDestination, programmatic: true);
    _scheduleRoutePolyline();
  }

  void _onAddHomeWorkPlace(PlaceType type) {
    HapticFeedbackHelper.light();
    context.push('/favorites');
  }

  Future<void> _loadSessionAndLocation() async {
    final phoneE164 = await SessionService.getClientPhoneE164();
    final clientId = await SessionService.getClientId();
    final name = await SessionService.getClientName();
    if (phoneE164 == null && clientId == null) {
      if (mounted) AppNavigationHelper.openClientLogin(context);
      return;
    }
    final phone8 =
        phoneE164?.replaceAll('+227', '').replaceAll(RegExp(r'\D'), '') ?? '';
    final effectiveClientId =
        WalletService.canonicalClientWalletId(
          clientId: clientId,
          phoneE164: phoneE164,
        ) ??
        (phone8.length >= 8 ? phone8 : null);
    if (effectiveClientId == null || effectiveClientId.isEmpty) {
      if (mounted) AppNavigationHelper.openClientLogin(context);
      return;
    }

    await WalletService.prepareClientWalletSession(
      clientId: clientId,
      phoneE164: phoneE164,
    );
    _walletSubscription?.cancel();
    _walletSubscription =
        WalletService.watchClientWalletForSession(
          clientId: clientId,
          phoneE164: phoneE164,
        ).listen((snapshot) {
          if (!mounted) return;
          setState(() {
            _walletBalance = snapshot.balance;
            _outstandingAmount = snapshot.outstandingAmount;
            _isLoadingWalletBalance = false;
          });
        });

    Position? pos = await LocationService.getLastKnownPosition();
    if (pos == null) pos = await LocationService.getCurrentPosition();
    if (pos != null) {
      final pickup = LatLng(pos.latitude, pos.longitude);
      if (!mounted) return;
      final wasPickupNull = _pickupLocation == null;
      setState(() {
        _isMyLocationLayerEnabled = true;
        _clientPhone = phone8;
        _clientPhoneE164 = phoneE164;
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
          if (_isDestinationPhase && _destinationLocation != null) {
            _centerDestination = _sanitizeCenter(_destinationLocation!);
            _loadAddressForCenter();
          } else if (_isDestinationPhase && widget.initialPickup != null) {
            _centerDestination = _sanitizeCenter(_pickupLocation ?? pickup);
          } else if (wasPickupNull || _isPickupPhase) {
            if (!_initialPickupCenterDone && !_hasUserManuallyMovedMap) {
              _initialPickupCenterDone = true;
              final userPoint = _sanitizeCenter(_pickupLocation ?? pickup);
              _centerDestination = userPoint;
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted &&
                    _pickupLocation != null &&
                    !_hasUserManuallyMovedMap &&
                    _isPickupPhase) {
                  _moveMapTo(
                    _pickupLocation!,
                    programmatic: true,
                    zoom: _pickupMapZoom,
                  );
                }
              });
            }
          }
        }
      });
      if (wasPickupNull) {
        _lastPickupAccuracy = pos.accuracy;
        _startPickupRefinement(pos.accuracy);
        unawaited(_upgradePickupPrecision());
        unawaited(_reverseGeocodePickupLabel());
      }
    } else {
      if (mounted) {
        setState(() {
          _clientPhone = phone8;
          _clientPhoneE164 = phoneE164;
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
      final snapshot = await WalletService.getClientWalletMerged(
        clientId: clientId,
        phoneE164: _clientPhoneE164,
      );
      if (!mounted) return;
      setState(() {
        _walletBalance = snapshot.balance;
        _outstandingAmount = snapshot.outstandingAmount;
      });
    } catch (_) {
      // Le flux stream reste la source de vérité.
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
    if (_paymentMethod != value ||
        (value != 'wallet' && _paymentTiming != 'after')) {
      setState(() {
        _paymentMethod = value;
        // Hors portefeuille : paiement en fin de course uniquement.
        if (value != 'wallet') {
          _paymentTiming = 'after';
        }
      });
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
    final digits = _passengerPhoneController.text.trim().replaceAll(
      RegExp(r'\D'),
      '',
    );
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

  String _paymentMethodLabel([String? method]) {
    switch (method ?? _paymentMethod) {
      case 'wallet':
        return 'Portefeuille';
      case 'cash':
        return 'Espèces';
      case 'nita':
        return 'NITA';
      case 'amana':
        return 'AMANA';
      default:
        return (method ?? _paymentMethod).toUpperCase();
    }
  }

  IconData _paymentMethodIcon([String? method]) {
    switch (method ?? _paymentMethod) {
      case 'wallet':
        return Icons.account_balance_wallet;
      case 'cash':
        return Icons.payments;
      case 'nita':
        return Icons.account_balance;
      case 'amana':
        return Icons.send_to_mobile;
      default:
        return Icons.payments_outlined;
    }
  }

  /// Libellé confirmation : choix client « Quand payer ? » dès l'étape options.
  String get _paymentTimingLabel =>
      _paymentTiming == 'now' ? 'Payer : Maintenant' : 'Payer : À la fin';

  String get _passengerSummaryLabel {
    if (_rideFor != 'other') return 'Pour moi-même';
    final name = _passengerNameController.text.trim();
    return name.isEmpty ? 'Pour quelqu\'un d\'autre' : name;
  }

  Widget _confirmationSheetHandle() {
    return Center(
      child: Container(
        width: 40,
        height: 4,
        margin: const EdgeInsets.only(bottom: 14),
        decoration: BoxDecoration(
          color: AppTheme.grey300,
          borderRadius: BorderRadius.circular(2),
        ),
      ),
    );
  }

  Future<void> _editConfirmationPaymentMethod() async {
    HapticFeedbackHelper.selection();
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final sheetBg = isDark ? AppTheme.darkCard : Colors.white;
    final cardBg = isDark ? AppTheme.darkSurfaceContainer : Colors.white;
    final borderColor = isDark ? AppTheme.darkBorder : AppTheme.grey200;

    await _showConfirmationEditSheet(
      () => showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (sheetContext) {
          return StatefulBuilder(
            builder: (context, setModalState) {
              Future<void> pick(String value) async {
                await _selectPaymentMethod(value);
                if (!mounted) return;
                setModalState(() {});
                if (sheetContext.mounted) Navigator.of(sheetContext).pop();
              }

              return Container(
                margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                padding: EdgeInsets.fromLTRB(
                  16,
                  12,
                  16,
                  16 + MediaQuery.paddingOf(sheetContext).bottom,
                ),
                decoration: BoxDecoration(
                  color: sheetBg,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _confirmationSheetHandle(),
                    Text(
                      'Mode de paiement',
                      style: GoogleFonts.poppins(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 14),
                    _buildPaymentMethodsPillTray(
                      cardBg: cardBg,
                      borderColor: borderColor,
                      isDark: isDark,
                      segmentedBg: isDark
                          ? AppTheme.darkSurfaceContainer
                          : AppTheme.grey200.withValues(alpha: 0.55),
                      onPick: pick,
                    ),
                    if (_paymentMethod == 'wallet') ...[
                      const SizedBox(height: 10),
                      _buildPaymentWalletMeta(
                        subtitle: _walletBalanceLabel(),
                        warningText: _step2WalletWarningText(),
                        isDark: isDark,
                      ),
                    ],
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }

  Future<void> _editConfirmationPaymentTiming() async {
    // Hors portefeuille : timing figé à « À la fin ».
    if (_paymentMethod != 'wallet') {
      if (_paymentTiming != 'after') {
        setState(() => _paymentTiming = 'after');
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Avec ${_paymentMethodLabel()}, le paiement se fait à la fin de la course.',
            style: GoogleFonts.poppins(),
          ),
        ),
      );
      return;
    }

    HapticFeedbackHelper.selection();
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final sheetBg = isDark ? AppTheme.darkCard : Colors.white;
    final cardBg = isDark ? AppTheme.darkSurfaceContainer : Colors.white;
    final borderColor = isDark ? AppTheme.darkBorder : AppTheme.grey200;

    await _showConfirmationEditSheet(
      () => showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (sheetContext) {
          return StatefulBuilder(
            builder: (context, setModalState) {
              void pick(String value) {
                if (_paymentTiming != value) {
                  HapticFeedbackHelper.selection();
                  setState(() => _paymentTiming = value);
                }
                setModalState(() {});
                if (sheetContext.mounted) Navigator.of(sheetContext).pop();
              }

              return Container(
                margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                padding: EdgeInsets.fromLTRB(
                  16,
                  12,
                  16,
                  16 + MediaQuery.paddingOf(sheetContext).bottom,
                ),
                decoration: BoxDecoration(
                  color: sheetBg,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _confirmationSheetHandle(),
                    Text(
                      'Quand payer ?',
                      style: GoogleFonts.poppins(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: _buildPaymentTimingChip(
                            value: 'after',
                            title: 'À la fin',
                            subtitle: '',
                            selected: _paymentTiming == 'after',
                            cardBg: cardBg,
                            borderColor: borderColor,
                            pillStyle: true,
                            compact: true,
                            onTapOverride: () => pick('after'),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _buildPaymentTimingChip(
                            value: 'now',
                            title: 'Maintenant',
                            subtitle: '',
                            selected: _paymentTiming == 'now',
                            cardBg: cardBg,
                            borderColor: borderColor,
                            pillStyle: true,
                            compact: true,
                            onTapOverride: () => pick('now'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }

  Future<void> _editConfirmationPassenger() async {
    HapticFeedbackHelper.selection();
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final sheetBg = isDark ? AppTheme.darkCard : Colors.white;
    final cardBg = isDark ? AppTheme.darkSurfaceContainer : Colors.white;
    final borderColor = isDark ? AppTheme.darkBorder : AppTheme.grey200;
    final activeBg = isDark ? AppTheme.darkCard : Colors.white;
    final segmentedBg = isDark
        ? AppTheme.darkSurfaceContainer
        : AppTheme.grey200.withOpacity(0.5);
    final sectionTitleColor = theme.colorScheme.onSurface;
    final subtitleColor = isDark
        ? AppTheme.darkTextSecondary
        : AppTheme.grey600;
    final labelColor = isDark ? AppTheme.darkTextSecondary : AppTheme.grey700;
    final tertiaryColor = isDark ? AppTheme.darkTextTertiary : AppTheme.grey500;

    await _showConfirmationEditSheet(
      () => showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (sheetContext) {
          return StatefulBuilder(
            builder: (context, setModalState) {
              final bottomInset = MediaQuery.viewInsetsOf(sheetContext).bottom;
              final safeBottom = MediaQuery.paddingOf(sheetContext).bottom;

              void setRideFor(String value) {
                HapticFeedbackHelper.selection();
                setState(() => _rideFor = value);
                setModalState(() {});
              }

              return Padding(
                padding: EdgeInsets.only(bottom: bottomInset),
                child: Container(
                  margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                  padding: EdgeInsets.fromLTRB(16, 12, 16, 16 + safeBottom),
                  decoration: BoxDecoration(
                    color: sheetBg,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _confirmationSheetHandle(),
                        Text(
                          'Pour qui ?',
                          style: GoogleFonts.poppins(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 12),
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
                                  onTap: () => setRideFor('me'),
                                  child: AnimatedContainer(
                                    duration: const Duration(milliseconds: 180),
                                    height: 40,
                                    decoration: BoxDecoration(
                                      color: _rideFor == 'me'
                                          ? activeBg
                                          : Colors.transparent,
                                      borderRadius: BorderRadius.circular(10),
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
                                  onTap: () => setRideFor('other'),
                                  child: AnimatedContainer(
                                    duration: const Duration(milliseconds: 180),
                                    height: 40,
                                    decoration: BoxDecoration(
                                      color: _rideFor == 'other'
                                          ? activeBg
                                          : Colors.transparent,
                                      borderRadius: BorderRadius.circular(10),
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
                        if (_rideFor == 'other') ...[
                          const SizedBox(height: 14),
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
                                const SizedBox(height: 10),
                                OutlinedButton.icon(
                                  onPressed: () async {
                                    await _pickPassengerFromContacts();
                                    if (mounted) setModalState(() {});
                                  },
                                  icon: const Icon(
                                    Icons.contacts_outlined,
                                    size: 20,
                                  ),
                                  label: const Text(
                                    'Choisir dans mes contacts',
                                  ),
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: AppTheme.primaryOrange,
                                    side: const BorderSide(
                                      color: AppTheme.primaryOrange,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 10),
                                TextField(
                                  controller: _passengerNameController,
                                  decoration: InputDecoration(
                                    labelText: 'Nom complet du passager',
                                    hintText: 'Ex: Amadou Diallo',
                                    fillColor: cardBg,
                                    filled: true,
                                    border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(10),
                                      borderSide: BorderSide(
                                        color: borderColor,
                                      ),
                                    ),
                                    enabledBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(10),
                                      borderSide: BorderSide(
                                        color: borderColor,
                                      ),
                                    ),
                                    labelStyle: GoogleFonts.poppins(
                                      color: labelColor,
                                    ),
                                    hintStyle: GoogleFonts.poppins(
                                      color: tertiaryColor,
                                    ),
                                    prefixIcon: Icon(
                                      Icons.person_outline,
                                      color: subtitleColor,
                                    ),
                                  ),
                                  style: GoogleFonts.poppins(
                                    color: theme.colorScheme.onSurface,
                                  ),
                                  textCapitalization: TextCapitalization.words,
                                  onChanged: (_) => setModalState(() {}),
                                ),
                                const SizedBox(height: 10),
                                TextField(
                                  controller: _passengerPhoneController,
                                  decoration: InputDecoration(
                                    labelText: 'Téléphone du passager',
                                    hintText: 'Ex: 90123456 ou +22790123456',
                                    fillColor: cardBg,
                                    filled: true,
                                    border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(10),
                                      borderSide: BorderSide(
                                        color: borderColor,
                                      ),
                                    ),
                                    enabledBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(10),
                                      borderSide: BorderSide(
                                        color: borderColor,
                                      ),
                                    ),
                                    labelStyle: GoogleFonts.poppins(
                                      color: labelColor,
                                    ),
                                    hintStyle: GoogleFonts.poppins(
                                      color: tertiaryColor,
                                    ),
                                    prefixIcon: Icon(
                                      Icons.phone_outlined,
                                      color: subtitleColor,
                                    ),
                                  ),
                                  style: GoogleFonts.poppins(
                                    color: theme.colorScheme.onSurface,
                                  ),
                                  keyboardType: TextInputType.phone,
                                  onChanged: (_) => setModalState(() {}),
                                ),
                              ],
                            ),
                          ),
                        ],
                        const SizedBox(height: 16),
                        SizedBox(
                          height: 50,
                          child: ElevatedButton(
                            onPressed: () {
                              final error = _validatePassengerStep2Input();
                              if (error != null) {
                                ScaffoldMessenger.of(this.context).showSnackBar(
                                  SnackBar(
                                    content: Text(error),
                                    backgroundColor: AppTheme.errorRed,
                                  ),
                                );
                                return;
                              }
                              HapticFeedbackHelper.selection();
                              setState(() {});
                              if (sheetContext.mounted) {
                                Navigator.of(sheetContext).pop();
                              }
                            },
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppTheme.primaryOrange,
                              foregroundColor: AppTheme.primaryBlack,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            child: Text(
                              'Valider',
                              style: GoogleFonts.poppins(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          );
        },
      ),
    );
    if (mounted) setState(() {});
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
    unawaited(_pickupPositionSub?.cancel());
    unawaited(_voiceInput.cancel());
    _connectivitySubscription?.cancel();
    _walletSubscription?.cancel();
    _destinationFocusNode.dispose();
    _pickupFocusNode.dispose();
    _destinationController.dispose();
    _pickupController.dispose();
    _passengerNameController.dispose();
    _passengerPhoneController.dispose();
    _pickupSheetCollapsed.dispose();
    _destSheetCollapsed.dispose();
    _mapUnderlayTimer?.cancel();
    _mapController = null;
    super.dispose();
  }

  /// Dernier point reverse-geocodé (évite appels redondants).
  LatLng? _lastGeocodedCenter;

  Future<void> _loadAddressForCenter({bool force = false}) async {
    if (_isLoadingAddress) return;
    if (!mounted) return;
    final center = _centerDestination;
    if (!force &&
        _lastGeocodedCenter != null &&
        LocationService.calculateDistance(
              _lastGeocodedCenter!.latitude,
              _lastGeocodedCenter!.longitude,
              center.latitude,
              center.longitude,
            ) <
            8) {
      return;
    }
    setState(() => _isLoadingAddress = true);
    try {
      // Coords pin = vérité ; geocode améliore uniquement le libellé (précision adresse).
      final precise = await LocationService.getPreciseAddressFromCoordinates(
        center.latitude,
        center.longitude,
      );
      final address = precise.address;
      if (mounted) {
        final isEditing = _isAddressFieldFocused;
        setState(() {
          if (_isPickupPhase) {
            if (!isEditing && _isHumanReadableAddress(address)) {
              _pickupAddress = address;
              _pickupController.text = address;
            } else if (!isEditing &&
                _pickupFromMyPosition &&
                _pickupController.text.trim().isEmpty) {
              _pickupAddress = 'Ma position';
              _pickupController.text = 'Ma position';
            }
            _pickupLocation = center;
          } else if (_destinationCoordsLocked || _hasUserManuallyMovedMap) {
            if (!isEditing) {
              _destinationAddress = address;
              _destinationController.text = address;
            }
            _destinationLocation = center;
          }
          _lastGeocodedCenter = center;
          _isLoadingAddress = false;
        });
        _scheduleRoutePolyline();
      }
    } catch (_) {
      if (mounted) {
        final isEditing = _isAddressFieldFocused;
        final fallbackAddress =
            'Point GPS (${_centerDestination.latitude.toStringAsFixed(5)}, '
            '${_centerDestination.longitude.toStringAsFixed(5)})';
        setState(() {
          if (_isPickupPhase) {
            if (!isEditing) {
              _pickupAddress = fallbackAddress;
              _pickupController.text = fallbackAddress;
            }
            if (!_pickupCoordsLocked || _pickupFromMyPosition) {
              _pickupLocation = _centerDestination;
            }
          } else if (_destinationCoordsLocked || _hasUserManuallyMovedMap) {
            if (!isEditing) {
              _destinationAddress = fallbackAddress;
              _destinationController.text = fallbackAddress;
            }
            if (!_destinationCoordsLocked) {
              _destinationLocation = _centerDestination;
            }
          }
          _isLoadingAddress = false;
        });
        _scheduleRoutePolyline();
      }
    }
  }

  bool _isHumanReadableAddress(String address) {
    final t = address.trim().toLowerCase();
    if (t.isEmpty) return false;
    if (t.startsWith('erreur') || t.startsWith('adresse non')) return false;
    if (t.startsWith('point gps')) return false;
    return true;
  }

  Future<void> _reverseGeocodePickupLabel() async {
    final pickup = _pickupLocation;
    if (pickup == null) return;
    try {
      final precise = await LocationService.getPreciseAddressFromCoordinates(
        pickup.latitude,
        pickup.longitude,
      );
      if (!mounted || !_pickupFromMyPosition || _pickupConfirmed) return;
      if (_pickupFocusNode.hasFocus) return;
      if (!_isHumanReadableAddress(precise.address)) return;
      setState(() {
        _pickupAddress = precise.address;
        _pickupController.text = precise.address;
      });
    } catch (_) {}
  }

  void _scheduleRoutePolyline() {
    if (_pickupLocation == null || _destinationLocation == null) return;
    // Skip si le trajet n'a presque pas bougé (évite Directions spam).
    if (_cachedRoutePickup != null &&
        _cachedRouteDest != null &&
        LocationService.calculateDistance(
              _cachedRoutePickup!.latitude,
              _cachedRoutePickup!.longitude,
              _pickupLocation!.latitude,
              _pickupLocation!.longitude,
            ) <
            12 &&
        LocationService.calculateDistance(
              _cachedRouteDest!.latitude,
              _cachedRouteDest!.longitude,
              _destinationLocation!.latitude,
              _destinationLocation!.longitude,
            ) <
            12) {
      return;
    }
    _routeDebounce?.cancel();
    _routeDebounce = Timer(const Duration(milliseconds: 500), () {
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
      // Étape 1 : ne jamais voler la caméra (pin central libre sous le doigt / tap).
      if (_step != 1) {
        await _fitMapToRouteIfNeeded();
      }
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

  /// Tap sur la carte : place le pin central exactement sur le point tapé, puis géocode.
  /// Caméra programmatique (ne pollue pas le flag « pan utilisateur » / ne se bat pas avec le lock).
  void _onMapTap(LatLng position) {
    if (!MapBounds.containsPosition(position)) return;
    HapticFeedbackHelper.light();
    FocusScope.of(context).unfocus();
    _geocodeDebounce?.cancel();
    _formReappearTimer?.cancel();
    final target = _sanitizeCenter(position);
    setState(() {
      _centerDestination = target;
      _hasUserManuallyMovedMap = true;
      _invalidatePriceQuote();
      if (_isPickupPhase) {
        _invalidatePickupConfirmation();
        _pickupLocation = target;
        _pickupCoordsLocked = true;
        _pickupFromMyPosition = false;
        _pickupSuggestions = [];
        _showPickupSuggestions = false;
      } else {
        _destinationCoordsLocked = true;
        _destinationLocation = target;
        _destinationSuggestions = [];
        _showDestinationSuggestions = false;
      }
      _setFormCollapsed(true);
    });
    if (_isPickupPhase) _stopPickupRefinement();
    _triggerCenterPinDropFeedback();
    // programmatic: true → idle suppress, pin reste sur le tap, pas de conflit lock.
    _moveMapTo(target, programmatic: true);
    _loadAddressForCenter(force: true);
  }

  LatLng? _lastCameraTarget;

  void _triggerCenterPinDropFeedback() {
    _centerPinKey.currentState?.drop();
  }

  bool get _inProgrammaticCameraWindow {
    final until = _ignoreUserCameraUntil;
    return until != null && DateTime.now().isBefore(until);
  }

  void _armProgrammaticCamera({
    Duration hold = const Duration(milliseconds: 1200),
  }) {
    _suppressCameraIdle = true;
    _ignoreUserCameraUntil = DateTime.now().add(hold);
  }

  void _setFormCollapsed(bool collapsed) {
    final notifier = _activeSheetCollapsed;
    if (notifier.value == collapsed) return;
    notifier.value = collapsed;
  }

  void _collapseAddressSheetFromMap() {
    _collapseAddressSheetFromUser();
  }

  /// Chevron / poignée : toujours replier, sans toucher à la caméra.
  void _collapseAddressSheetFromUser([AddressCapturePhase? phase]) {
    _formReappearTimer?.cancel();
    FocusManager.instance.primaryFocus?.unfocus();
    _showPickupSuggestions = false;
    _showDestinationSuggestions = false;
    final notifier = _sheetCollapsedFor(phase ?? _addressPhase);
    if (notifier.value == true) return;
    notifier.value = true;
  }

  /// Uniquement un tap utilisateur sur le modal (poignée, champ, micro).
  void _expandAddressSheet([AddressCapturePhase? phase]) {
    _formReappearTimer?.cancel();
    final notifier = _sheetCollapsedFor(phase ?? _addressPhase);
    if (notifier.value == false) return;
    notifier.value = false;
  }

  void _onCameraMoveStarted() {
    // Uniquement l'animation GPS/programmatique en cours — pas une fenêtre
    // de 1,2 s qui avale le drag utilisateur et empêche le repli.
    if (_isAnimatingCamera || _addressPhaseTransitioning) return;
    _userIsPanningMap = true;
    _hasUserManuallyMovedMap = true;
    _collapseAddressSheetFromMap();
  }

  void _onCameraMove(CameraPosition position) {
    _lastCameraTarget = position.target;
    if (_isAnimatingCamera ||
        _suppressCameraIdle ||
        _addressPhaseTransitioning) {
      return;
    }
    if (_userIsPanningMap) {
      _collapseAddressSheetFromMap();
    }
  }

  void _beginAddressPhaseTransition() {
    // Bloque seulement le géocode / lock destination des events caméra
    // résiduels — plus le repli utilisateur (1,6 s trop long).
    _addressPhaseTransitioning = true;
    _userIsPanningMap = false;
    _armProgrammaticCamera(hold: const Duration(milliseconds: 400));
    Future<void>.delayed(const Duration(milliseconds: 1400), () {
      if (!mounted) return;
      _addressPhaseTransitioning = false;
      _userIsPanningMap = false;
      _suppressCameraIdle = true;
      Future<void>.delayed(const Duration(milliseconds: 220), () {
        if (!mounted) return;
        _suppressCameraIdle = false;
      });
    });
  }

  void _onCameraIdle() {
    if (_inProgrammaticCameraWindow || _addressPhaseTransitioning) {
      // Ne pas laisser un pan « fuiter » après un recenter programmé
      // (sinon 2e saut du pin ~1 s plus tard).
      _userIsPanningMap = false;
      return;
    }
    if (_suppressCameraIdle) {
      _suppressCameraIdle = false;
      _userIsPanningMap = false;
      return;
    }
    if (_lastCameraTarget == null) return;
    if (!MapBounds.containsPosition(_lastCameraTarget!)) return;

    // Pan utilisateur : le pin central suit toujours la caméra (indépendant du lock).
    // Sans pan : ne pas écraser une adresse verrouillée (suggestion / tap).
    final userPanning = _userIsPanningMap;
    if (userPanning) {
      _commitUserPanToPin(_lastCameraTarget!);
    } else {
      if (_isAddressFieldFocused) return;
      if (_isPickupPhase && _pickupConfirmed) return;
      if (_isPickupPhase && _pickupCoordsLocked && !_pickupFromMyPosition) {
        return;
      }
      if (_isDestinationPhase && _destinationCoordsLocked) return;
    }

    _geocodeDebounce?.cancel();
    _geocodeDebounce = Timer(const Duration(milliseconds: 280), () async {
      if (!mounted || _lastCameraTarget == null) return;
      final target = _lastCameraTarget!;
      final prev = _isPickupPhase ? _pickupLocation : _destinationLocation;
      final movedMeters = prev == null
          ? 999.0
          : LocationService.calculateDistance(
              prev.latitude,
              prev.longitude,
              target.latitude,
              target.longitude,
            );
      // Ignore micro-mouvements (évite geocode/route spam).
      if (!userPanning && movedMeters < 8) return;

      setState(() {
        _centerDestination = target;
        if (_isPickupPhase) {
          _pickupLocation = target;
        } else if (_destinationCoordsLocked || _hasUserManuallyMovedMap) {
          _destinationLocation = target;
        }
      });
      if (movedMeters >= 8) {
        await _loadAddressForCenter();
        _scheduleRoutePolyline();
      }
    });
  }

  void _commitUserPanToPin(LatLng target) {
    _userIsPanningMap = false;
    setState(() {
      _centerDestination = target;
      _hasUserManuallyMovedMap = true;
      _invalidatePriceQuote();
      if (_isPickupPhase) {
        _invalidatePickupConfirmation();
        _pickupLocation = target;
        _pickupCoordsLocked = true;
        _pickupFromMyPosition = false;
      } else {
        _destinationCoordsLocked = true;
        _destinationLocation = target;
      }
    });
    if (_isPickupPhase) _stopPickupRefinement();
    _triggerCenterPinDropFeedback();
  }

  void _onDestinationFieldTap() {
    if (!_destinationFocusNode.hasFocus) {
      _destinationFocusNode.requestFocus();
    }
    _expandAddressSheet(AddressCapturePhase.destination);
    setState(() {
      _showDestinationSuggestions = true;
      _showPickupSuggestions = false;
    });
  }

  void _onPickupFieldTap() {
    if (!_pickupFocusNode.hasFocus) {
      _pickupFocusNode.requestFocus();
    }
    _expandAddressSheet(AddressCapturePhase.pickup);
    setState(() {
      _showPickupSuggestions = true;
      _showDestinationSuggestions = false;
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
    _destinationSearchDebounce = Timer(
      const Duration(milliseconds: 250),
      () async {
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
      },
    );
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
      _invalidatePriceQuote();
    });
    _formReappearTimer?.cancel();
    FocusScope.of(context).unfocus();
    _triggerCenterPinDropFeedback();
    _moveMapTo(_centerDestination, programmatic: true);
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
          MapBounds.containsPosition(LatLng(match.latitude, match.longitude))) {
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
        _triggerCenterPinDropFeedback();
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
      _invalidatePickupConfirmation();
      _pickupAddress = s.address;
      _pickupController.text = s.address;
      _pickupLocation = LatLng(s.latitude, s.longitude);
      _pickupCoordsLocked = true;
      _pickupSuggestions = [];
      _showPickupSuggestions = false;
      _centerDestination = _sanitizeCenter(_pickupLocation!);
      _invalidatePriceQuote();
    });
    _formReappearTimer?.cancel();
    FocusScope.of(context).unfocus();
    _triggerCenterPinDropFeedback();
    _moveMapTo(_centerDestination, programmatic: true);
    _scheduleRoutePolyline();
  }

  Future<void> _geocodePickupFromField() async {
    if (_pickupCoordsLocked &&
        _pickupLocation != null &&
        !_pickupFromMyPosition) {
      return;
    }
    if (_pickupSuggestions.isNotEmpty) {
      _selectPickupSuggestion(_pickupSuggestions.first);
      return;
    }
    final txt = _pickupController.text.trim();
    if (txt.length < 2) return;
    if (txt.toLowerCase() == 'ma position' || isMyPositionVoiceCommand(txt)) {
      await _useMyLocationForPickup();
      return;
    }
    if (_isLoadingAddress) return;
    if (!mounted) return;
    FocusScope.of(context).unfocus();
    setState(() => _isLoadingAddress = true);
    try {
      final match = await AddressSearchService.resolveBestMatch(txt);
      if (match != null &&
          mounted &&
          MapBounds.containsPosition(LatLng(match.latitude, match.longitude))) {
        _selectPickupSuggestion(match);
        if (mounted) setState(() => _isLoadingAddress = false);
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

  /// Marqueurs étape 1 : point bleu au départ (position client).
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
    final accuracy = _lastPickupAccuracy;
    final radius = LocationService.accuracyHaloRadius(accuracy);
    final isGood = accuracy != null && accuracy <= _goodAccuracyMeters;
    final color = isGood ? const Color(0xFF1E88E5) : const Color(0xFFFFA000);
    return {
      Circle(
        circleId: const CircleId('client_location_halo'),
        center: pickup,
        radius: radius,
        fillColor: color.withValues(alpha: 0.14),
        strokeColor: color.withValues(alpha: 0.42),
        strokeWidth: 2,
      ),
    };
  }

  Future<void> _fitMapToRouteIfNeeded() async {
    // Jamais voler le contrôle après pan/tap utilisateur (toutes plateformes).
    if (_hasUserManuallyMovedMap) return;
    if (_step == 1) return;
    final pickup = _pickupLocation;
    final dest = _destinationLocation;
    if (pickup == null || dest == null || _samePoint(pickup, dest)) return;
    // Ne pas bouger la carte tant que la destination n'est pas choisie explicitement.
    if (!_destinationCoordsLocked &&
        _destinationController.text.trim().isEmpty) {
      return;
    }
    try {
      final ctrl = await _activeMapController();
      if (ctrl == null) return;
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

  /// Contrôleur de la GoogleMap étape 1 encore montée. Jamais l'ancien
  /// Completer (il ne se complète qu'une fois : GPS/pin morts au remount).
  Future<GoogleMapController?> _activeMapController() async {
    final live = _mapController;
    if (live != null) return live;
    if (_step != 1 && !_keepMapUnderlay) return null;
    try {
      return await _mapCompleter.future.timeout(const Duration(seconds: 2));
    } catch (_) {
      return _mapController;
    }
  }

  void _clearTransientCameraFlags() {
    _isAnimatingCamera = false;
    _userIsPanningMap = false;
    _suppressCameraIdle = false;
    _addressPhaseTransitioning = false;
    _ignoreUserCameraUntil = null;
  }

  /// Lâche le contrôleur une fois la HtmlElementView démontée.
  void _invalidateStep1MapController() {
    _mapController = null;
    if (_mapCompleter.isCompleted) {
      _mapCompleter = Completer<GoogleMapController>();
    }
  }

  /// Nouvelle instance Maps (epoch) + Completer neuf — mêmes gestes qu'à l'ouverture.
  void _prepareFreshStep1Map() {
    _mapEpoch++;
    _invalidateStep1MapController();
    _clearTransientCameraFlags();
  }

  void _bindStep1MapController(GoogleMapController ctrl) {
    _mapController = ctrl;
    if (!_mapCompleter.isCompleted) {
      _mapCompleter.complete(ctrl);
    }
  }

  Future<void> _recenterStep1Map() async {
    if (!mounted || _step != 1) return;
    final target = _sanitizeCenter(
      _isDestinationPhase
          ? (_destinationLocation ?? _pickupLocation ?? _centerDestination)
          : (_pickupLocation ?? _centerDestination),
    );
    _centerDestination = target;
    await _moveMapTo(
      target,
      programmatic: true,
      zoom: _isPickupPhase ? _pickupMapZoom : _destinationMapZoom,
    );
  }

  Future<void> _moveMapTo(
    LatLng target, {
    bool programmatic = false,
    double? zoom,
  }) async {
    final nextZoom =
        zoom ?? (_isPickupPhase ? _pickupMapZoom : _destinationMapZoom);
    final ctrl = await _activeMapController();
    if (ctrl == null) {
      if (programmatic) _suppressCameraIdle = false;
      return;
    }
    if (programmatic) {
      _isAnimatingCamera = true;
      _armProgrammaticCamera();
    }
    try {
      await ctrl.animateCamera(
        CameraUpdate.newCameraPosition(
          CameraPosition(target: target, zoom: nextZoom),
        ),
      );
    } catch (_) {
      if (programmatic) _suppressCameraIdle = false;
    } finally {
      _isAnimatingCamera = false;
    }
  }

  void _followRefinedPickupOnMap(LatLng point) {
    if (!_isPickupPhase ||
        !_pickupFromMyPosition ||
        _hasUserManuallyMovedMap ||
        _pickupConfirmed) {
      return;
    }
    _centerDestination = point;
    // Modal ouvert : ne pas animer la caméra (ça bloquerait le repli au drag).
    if (!_pickupSheetCollapsed.value) return;
    _moveMapTo(point, programmatic: true, zoom: _pickupMapZoom);
  }

  @override
  void didPopNext() {
    if (!mounted) return;
    // Bottom sheets d'édition (paiement / timing / passager) ou étape confirmation :
    // ne jamais réinitialiser le parcours — rester sur place.
    if (_suppressReservationResetOnNextPop || _step >= 3) {
      final fromEditSheet = _suppressReservationResetOnNextPop;
      _suppressReservationResetOnNextPop = false;
      // Publication overlay : HtmlElementView web souvent figée au pop.
      if (_step >= 3 && !fromEditSheet) {
        setState(() => _confirmationMapEpoch++);
      }
      return;
    }
    if (widget.embeddedInDashboard && _step > 1) {
      _resetReservationFlow();
      return;
    }
    if (_step == 1) {
      if (_mapController == null && _mapCompleter.isCompleted) {
        _prepareFreshStep1Map();
        setState(() {});
      }
      unawaited(_restoreMapCamera());
    }
  }

  /// Affiche une feuille d'édition sur la confirmation sans déclencher le reset RouteAware.
  Future<T?> _showConfirmationEditSheet<T>(
    Future<T?> Function() showSheet,
  ) async {
    _suppressReservationResetOnNextPop = true;
    try {
      return await showSheet();
    } finally {
      // didPopNext a en général déjà consommé le flag ; filet de sécurité.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _suppressReservationResetOnNextPop = false;
      });
    }
  }

  /// Réinitialise le flux après annulation ou retour au dashboard.
  void _resetReservationFlow() {
    _geocodeDebounce?.cancel();
    _routeDebounce?.cancel();
    _formReappearTimer?.cancel();
    _stopPickupRefinement();
    _destinationController.clear();
    _pickupController.text = _pickupFromMyPosition
        ? 'Ma position'
        : _pickupAddress;
    unawaited(_voiceInput.cancel());
    _suppressAddressNavRestore = true;
    _addressNavKey.currentState?.popUntil((route) => route.isFirst);
    _suppressAddressNavRestore = false;
    final mapWasUnmounted = _step != 1 && !_keepMapUnderlay;
    if (mapWasUnmounted) {
      _prepareFreshStep1Map();
    } else {
      _clearTransientCameraFlags();
    }
    setState(() {
      _step = 1;
      _keepMapUnderlay = true;
      _addressPhase = AddressCapturePhase.pickup;
      _pickupConfirmed = false;
      _destinationPageOpen = false;
      _pickupCameraSnapshot = null;
      _pickupMapMovedSnapshot = false;
      _isVoiceListening = false;
      _isSubmitting = false;
      _hasUserManuallyMovedMap = false;
      _initialPickupCenterDone = false;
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
    _pickupSheetCollapsed.value = true;
    _destSheetCollapsed.value = false;
    _moveMapTo(_centerDestination, programmatic: true);
  }

  /// Recentre la carte au retour d'une autre page (recharge, annulation, etc.)
  Future<void> _restoreMapCamera() async {
    if (_hasUserManuallyMovedMap) return;
    if (_isDestinationPhase && _destinationLocation != null) {
      _moveMapTo(_destinationLocation!, programmatic: true);
    } else if (_pickupLocation != null) {
      _moveMapTo(
        _pickupLocation!,
        programmatic: true,
        zoom: _isPickupPhase ? _pickupMapZoom : _destinationMapZoom,
      );
    }
  }

  Future<void> _snapshotPickupCamera() async {
    _pickupMapMovedSnapshot = _hasUserManuallyMovedMap;
    final fallbackTarget = _sanitizeCenter(
      _pickupLocation ?? _centerDestination,
    );
    try {
      final ctrl = await _activeMapController();
      if (ctrl == null) {
        _pickupCameraSnapshot = CameraPosition(
          target: fallbackTarget,
          zoom: _pickupMapZoom,
        );
        return;
      }
      final zoom = await ctrl.getZoomLevel();
      _pickupCameraSnapshot = CameraPosition(
        target: _pickupLocation ?? fallbackTarget,
        zoom: zoom,
      );
    } catch (_) {
      _pickupCameraSnapshot = CameraPosition(
        target: fallbackTarget,
        zoom: _pickupMapZoom,
      );
    }
  }

  Future<void> _goToDestinationPhase() async {
    if (!_canProceedFromPickup) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Choisissez un point de départ dans les suggestions, sur la carte, ou utilisez « Ma position ».',
            ),
            backgroundColor: AppTheme.errorRed,
          ),
        );
      }
      return;
    }
    if (_destinationPageOpen ||
        _addressPhase == AddressCapturePhase.destination) {
      return;
    }
    await _voiceInput.cancel();
    if (!mounted) return;
    FocusScope.of(context).unfocus();
    _formReappearTimer?.cancel();
    await _snapshotPickupCamera();
    if (!mounted) return;
    _stopPickupRefinement();
    _beginAddressPhaseTransition();
    _destinationPageOpen = true;
    setState(() {
      _pickupConfirmed = true;
      _addressPhase = AddressCapturePhase.destination;
      _isVoiceListening = false;
      _showPickupSuggestions = false;
      _hasUserManuallyMovedMap = false;
      _userIsPanningMap = false;
      if (!_destinationCoordsLocked) {
        _destinationAddress = '';
        _destinationController.clear();
        _destinationLocation = null;
        _destinationSuggestions = [];
        _showDestinationSuggestions = false;
      }
      if (_pickupLocation != null) {
        _centerDestination = _sanitizeCenter(
          _destinationLocation ?? _pickupLocation!,
        );
      }
    });
    _pickupSheetCollapsed.value = true;
    _destSheetCollapsed.value = false;
    final nav = _addressNavKey.currentState;
    if (nav != null && !nav.canPop()) {
      unawaited(nav.pushNamed(_kAddressDestinationRoute));
    }
    final target = _destinationLocation ?? _pickupLocation;
    if (target != null) {
      unawaited(_moveMapTo(target, programmatic: true));
    }
  }

  Future<void> _goToPickupPhase() async {
    await _voiceInput.cancel();
    if (!mounted) return;
    FocusScope.of(context).unfocus();
    _formReappearTimer?.cancel();
    final nav = _addressNavKey.currentState;
    if (nav != null && nav.canPop()) {
      nav.pop();
      return;
    }
    await _restorePickupPage();
  }

  /// Restaure la page pickup (données confirmées + caméra) après pop dest.
  Future<void> _restorePickupPage() async {
    if (!mounted || _restoringPickupPage || _step != 1) return;
    _restoringPickupPage = true;
    try {
      await _voiceInput.cancel();
      if (!mounted) return;
      FocusScope.of(context).unfocus();
      _formReappearTimer?.cancel();
      _beginAddressPhaseTransition();
      setState(() {
        _addressPhase = AddressCapturePhase.pickup;
        _destinationPageOpen = false;
        _isVoiceListening = false;
        _showDestinationSuggestions = false;
        _hasUserManuallyMovedMap = _pickupMapMovedSnapshot;
        _userIsPanningMap = false;
        if (_pickupLocation != null) {
          _centerDestination = _sanitizeCenter(_pickupLocation!);
        }
      });
      final snap = _pickupCameraSnapshot;
      if (snap != null) {
        await _moveMapTo(snap.target, programmatic: true, zoom: snap.zoom);
      } else if (_pickupLocation != null) {
        await _moveMapTo(
          _pickupLocation!,
          programmatic: true,
          zoom: _pickupMapZoom,
        );
      }
    } finally {
      _restoringPickupPage = false;
    }
  }

  Future<void> _toggleVoiceInput() async {
    if (_isVoiceListening) {
      await _voiceInput.stop();
      if (mounted) setState(() => _isVoiceListening = false);
      return;
    }
    _expandAddressSheet();
    setState(() {
      _isVoiceListening = true;
    });
    FocusScope.of(context).unfocus();
    final started = await _voiceInput.start(
      onResult: (text, isFinal) {
        if (!mounted) return;
        unawaited(_applyVoiceTranscript(text, isFinal: isFinal));
      },
      onError: (message) {
        if (!mounted || message.trim().isEmpty) return;
        setState(() => _isVoiceListening = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(message), backgroundColor: AppTheme.errorRed),
        );
      },
      onDone: () {
        if (mounted) setState(() => _isVoiceListening = false);
      },
    );
    if (!started && mounted) {
      setState(() => _isVoiceListening = false);
    }
  }

  Future<void> _applyVoiceTranscript(
    String text, {
    required bool isFinal,
  }) async {
    if (_isPickupPhase) {
      _pickupController.value = TextEditingValue(
        text: text,
        selection: TextSelection.collapsed(offset: text.length),
      );
      setState(() {
        _invalidatePickupConfirmation();
        _showPickupSuggestions = true;
        _showDestinationSuggestions = false;
      });
      if (!isFinal) {
        await _searchPickup(text);
        return;
      }
      if (isMyPositionVoiceCommand(text)) {
        await _useMyLocationForPickup();
        return;
      }
      setState(() {
        _pickupCoordsLocked = false;
        _pickupFromMyPosition = false;
        _invalidatePriceQuote();
      });
      try {
        final list = await AddressSearchService.searchAddresses(text);
        if (!mounted) return;
        setState(() {
          _pickupSuggestions = list;
          _showPickupSuggestions = true;
          _isSearchingPickup = false;
        });
        if (list.isNotEmpty) {
          _selectPickupSuggestion(list.first);
          return;
        }
      } catch (_) {}
      await _geocodePickupFromField();
      return;
    }

    _destinationController.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
    setState(() {
      _showDestinationSuggestions = true;
      _showPickupSuggestions = false;
    });
    if (!isFinal) {
      await _searchDestination(text);
      return;
    }
    setState(() {
      _destinationCoordsLocked = false;
      _invalidatePriceQuote();
    });
    try {
      final list = await AddressSearchService.searchAddresses(text);
      if (!mounted) return;
      setState(() {
        _destinationSuggestions = list;
        _showDestinationSuggestions = list.isNotEmpty;
      });
      if (list.isNotEmpty) {
        _selectDestinationSuggestion(list.first);
        return;
      }
    } catch (_) {}
    await _geocodeDestinationFromField();
  }

  void _stopPickupRefinement() {
    _pickupRefinementTimer?.cancel();
    _pickupRefinementTimer = null;
    unawaited(_pickupPositionSub?.cancel());
    _pickupPositionSub = null;
    _pickupWatchStartedAt = null;
  }

  bool get _isPickupAccuracyRefining =>
      _pickupFromMyPosition &&
      _step == 1 &&
      (_pickupPositionSub != null || _pickupRefinementTimer != null);

  /// Last-known est souvent trop optimiste : on lance toujours un fix frais + stream.
  void _startPickupRefinement(double initialAccuracy) {
    _stopPickupRefinement();
    _lastPickupAccuracy = initialAccuracy;
    _pickupRefinementCount = 0;
    _pickupHasFreshFix = false;
    _pickupWatchStartedAt = DateTime.now();
    unawaited(_upgradePickupPrecision());
    _listenPickupPositionStream();
    _schedulePickupRefinementFallback();
  }

  void _listenPickupPositionStream() {
    _pickupPositionSub?.cancel();
    try {
      _pickupPositionSub =
          LocationService.getPositionStream(
            mode: LocationPrecisionMode.booking,
          ).listen(
            (pos) => _applyPickupGpsFix(pos, isFreshFix: true),
            onError: (_) {},
          );
    } catch (_) {}
  }

  void _schedulePickupRefinementFallback() {
    final interval = kIsWeb
        ? const Duration(seconds: 4)
        : const Duration(seconds: 3);
    void scheduleNext() {
      if (!mounted ||
          !_pickupFromMyPosition ||
          _pickupConfirmed ||
          !_isPickupPhase ||
          _step != 1 ||
          _pickupRefinementCount >= _maxPickupRefinements) {
        _pickupRefinementTimer?.cancel();
        _pickupRefinementTimer = null;
        return;
      }
      if (_pickupHasFreshFix &&
          (_lastPickupAccuracy ?? 999) <= _goodAccuracyMeters) {
        _pickupRefinementTimer?.cancel();
        _pickupRefinementTimer = null;
        return;
      }
      _pickupRefinementTimer = Timer(interval, () async {
        if (!mounted) return;
        await _refinePickupLocation();
        if (mounted) scheduleNext();
      });
    }

    scheduleNext();
  }

  void _applyPickupGpsFix(Position pos, {required bool isFreshFix}) {
    if (!mounted || !_pickupFromMyPosition || _step != 1) return;
    if (_pickupConfirmed || !_isPickupPhase) return;
    if (_pickupWatchStartedAt != null &&
        DateTime.now().difference(_pickupWatchStartedAt!) >
            const Duration(seconds: 50) &&
        _pickupHasFreshFix &&
        (_lastPickupAccuracy ?? 999) <= _acceptableAccuracyMeters) {
      _stopPickupRefinement();
      return;
    }

    final acc = pos.accuracy;
    final prevAcc = _lastPickupAccuracy ?? double.infinity;
    final improved = acc < prevAcc - 0.8;
    if (!improved && _pickupHasFreshFix && !isFreshFix) return;
    if (!improved && _pickupHasFreshFix && acc >= prevAcc) return;

    final latLng = LatLng(pos.latitude, pos.longitude);
    final prev = _pickupLocation;
    setState(() {
      _pickupLocation = latLng;
      _lastPickupAccuracy = acc;
      _pickupHasFreshFix = _pickupHasFreshFix || isFreshFix;
    });
    final moved = prev == null
        ? 999.0
        : LocationService.calculateDistance(
            prev.latitude,
            prev.longitude,
            latLng.latitude,
            latLng.longitude,
          );
    if (moved >= 15 &&
        (_destinationCoordsLocked ||
            _destinationController.text.trim().isNotEmpty)) {
      _scheduleRoutePolyline();
    }
    _followRefinedPickupOnMap(latLng);
    if (_pickupHasFreshFix && acc <= _goodAccuracyMeters) {
      unawaited(_pickupPositionSub?.cancel());
      _pickupPositionSub = null;
      _pickupRefinementTimer?.cancel();
      _pickupRefinementTimer = null;
    }
  }

  /// Remplace un last-known (souvent trop « précis ») par un fix booking frais.
  Future<void> _upgradePickupPrecision() async {
    if (!_pickupFromMyPosition || _step != 1 || _pickupConfirmed) return;
    try {
      final pos = await LocationService.getCurrentPosition(
        mode: LocationPrecisionMode.booking,
      );
      if (pos == null || !mounted || !_pickupFromMyPosition) return;
      _applyPickupGpsFix(pos, isFreshFix: true);
    } catch (_) {}
  }

  Future<bool> _refinePickupLocation() async {
    if (!_pickupFromMyPosition ||
        _step != 1 ||
        _pickupConfirmed ||
        !_isPickupPhase ||
        _pickupRefinementCount >= _maxPickupRefinements) {
      return false;
    }
    _pickupRefinementCount++;
    try {
      final pos = await LocationService.getCurrentPosition(
        mode: LocationPrecisionMode.booking,
        lightweight: false,
      );
      if (pos == null || !mounted) {
        return _pickupRefinementCount < _maxPickupRefinements;
      }
      _applyPickupGpsFix(pos, isFreshFix: true);
      return !_pickupHasFreshFix ||
          (_lastPickupAccuracy ?? 999) > _goodAccuracyMeters;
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
              content: Text(
                'Impossible d\'obtenir la position. Vérifiez le GPS.',
              ),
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
        _pickupConfirmed = false;
        _pickupCoordsLocked = false;
        _pickupLocation = latLng;
        _lastPickupAccuracy = pos.accuracy;
        _pickupAddress = addr;
        _pickupController.text = addr;
        _showPickupSuggestions = false;
        _isMyPositionLoading = false;
        _centerDestination = latLng;
        _hasUserManuallyMovedMap = false;
        _invalidatePriceQuote();
      });
      _moveMapTo(latLng, programmatic: true, zoom: _pickupMapZoom);
      _scheduleRoutePolyline();
      _startPickupRefinement(pos.accuracy);
      unawaited(_reverseGeocodePickupLabel());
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

  Future<void> _useMyLocationForDestination() async {
    if (_isMyPositionLoading) return;
    setState(() => _isMyPositionLoading = true);
    try {
      final pos = await LocationService.getCurrentPosition();
      if (pos == null || !mounted) {
        if (mounted) {
          setState(() => _isMyPositionLoading = false);
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Impossible d\'obtenir la position. Vérifiez le GPS.',
              ),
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
        _isMyPositionLoading = false;
        _destinationLocation = latLng;
        _destinationAddress = addr;
        _destinationController.text = addr;
        _destinationCoordsLocked = true;
        _showDestinationSuggestions = false;
        _centerDestination = latLng;
        _hasUserManuallyMovedMap = true;
        _invalidatePriceQuote();
      });
      _moveMapTo(latLng, programmatic: true, zoom: _destinationMapZoom);
      _scheduleRoutePolyline();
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

  void _goToReservationStep(int step) {
    if (step == _step) return;
    _mapUnderlayTimer?.cancel();
    final leavingMap = _step == 1 && step != 1;
    final returningToMap = step == 1 && _step != 1;
    if (leavingMap && mounted) {
      FocusScope.of(context).unfocus();
      _suppressAddressNavRestore = true;
    }
    if (returningToMap) {
      if (!_keepMapUnderlay) {
        _prepareFreshStep1Map();
      } else {
        _clearTransientCameraFlags();
      }
    }
    setState(() {
      _step = step;
      if (step == 1) {
        _suppressAddressNavRestore = false;
      }
      if (step == 1 || leavingMap) {
        _keepMapUnderlay = true;
      }
    });
    if (leavingMap) {
      // Laisse l’opacité de l’étape 2 atteindre 1 avant de démonter Maps.
      _mapUnderlayTimer = Timer(
        _stepTransitionDuration + const Duration(milliseconds: 48),
        () {
          if (!mounted || _step == 1) return;
          setState(() => _keepMapUnderlay = false);
          _invalidateStep1MapController();
        },
      );
    }
    if (returningToMap) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _step != 1) return;
        unawaited(_recenterStep1Map());
      });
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
    if (!mounted) return;

    _stopPickupRefinement();
    unawaited(_voiceInput.cancel());
    setState(() {
      _showDestinationSuggestions = false;
      _showPickupSuggestions = false;
      _isVoiceListening = false;
      _isCalculatingRoute = true;
    });
    try {
      await _calculateRouteAndPrice(forceRecalculatePrice: true);
    } finally {
      if (mounted) {
        _isCalculatingRoute = false;
        _goToReservationStep(2);
        unawaited(_loadCategoryEstimates());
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
    _goToReservationStep(3);
  }

  Future<void> _loadCategoryEstimates() async {
    if (_pickupLocation == null || _estimatedDistance == null) return;
    if (!mounted) return;

    setState(() => _isLoadingCategoryEstimates = true);
    try {
      final lat = _pickupLocation!.latitude;
      final lng = _pickupLocation!.longitude;
      final newEta = <String, int?>{};
      final newPrices = <String, double?>{};

      for (final entry in _categoryServiceTypes.entries) {
        final category = entry.key;
        final serviceType = entry.value;

        try {
          final drivers = await _firestore.getNearbyDrivers(
            latitude: lat,
            longitude: lng,
            maxDistanceKm: 15,
            limit: 1,
            serviceType: serviceType,
          );
          if (drivers.isNotEmpty) {
            final driver = drivers.first;
            final loc = driver.location;
            if (loc != null) {
              final driverLat = loc['lat'] ?? loc['latitude'];
              final driverLng = loc['lng'] ?? loc['longitude'] ?? loc['lon'];
              if (driverLat != null && driverLng != null) {
                final dLat = (driverLat is num)
                    ? driverLat.toDouble()
                    : double.tryParse('$driverLat');
                final dLng = (driverLng is num)
                    ? driverLng.toDouble()
                    : double.tryParse('$driverLng');
                if (dLat != null && dLng != null) {
                  final distanceKm =
                      RouteService.calculateDistance(lat, lng, dLat, dLng) /
                      1000;
                  newEta[category] = (distanceKm / 25 * 60).ceil().clamp(1, 99);
                }
              }
            }
          }
        } catch (_) {
          newEta[category] = null;
        }

        try {
          final priceResult = await PricingService.calculatePrice(
            distanceKm: _estimatedDistance!,
            durationMinutes: _estimatedDuration ?? 1,
            serviceCategory: category,
            rideMode: 'solo',
            rideDateTime: _quotedRideDateTime ?? DateTime.now(),
            isAirportTrip: PricingService.isAirportRideFromAddresses(
              pickupAddress: _pickupAddress,
              destinationAddress: _destinationAddress,
            ),
          );
          newPrices[category] = priceResult.finalPrice;
        } catch (_) {
          newPrices[category] = null;
        }
      }

      if (!mounted) return;
      setState(() {
        _categoryEtaMinutes
          ..clear()
          ..addAll(newEta);
        _categoryPrices
          ..clear()
          ..addAll(newPrices);
        _isLoadingCategoryEstimates = false;
      });
    } catch (_) {
      if (mounted) setState(() => _isLoadingCategoryEstimates = false);
    }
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

  Future<void> _calculateRouteAndPrice({
    bool forceRecalculatePrice = false,
  }) async {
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
        });
        _lockPriceQuote();
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _estimatedDistance = distanceKm;
          _estimatedDuration = durationMinutes;
        });
      }
    }
  }

  bool get _canSubmitBooking =>
      !_isSubmitting &&
      _estimatedPrice != null &&
      ((_clientId != null && _clientId!.isNotEmpty) ||
          (_clientPhone != null && _clientPhone!.length >= 8));

  Future<void> _submitBooking() async {
    final passengerError = _validatePassengerStep2Input();
    if (passengerError != null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(passengerError),
            backgroundColor: AppTheme.errorRed,
          ),
        );
        await _editConfirmationPassenger();
      }
      return;
    }
    final effectiveClientId = _clientId ?? _clientPhone;
    if (effectiveClientId == null || effectiveClientId.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Connectez-vous pour réserver une course.'),
            backgroundColor: AppTheme.primaryOrange,
          ),
        );
        AppNavigationHelper.openClientLogin(context);
      }
      return;
    }
    if (_pickupLocation == null || _destinationLocation == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              _addressValidationError() ??
                  'Choisissez un point de départ et une destination.',
            ),
            backgroundColor: AppTheme.errorRed,
          ),
        );
      }
      return;
    }
    if (_paymentMethod == 'wallet') {
      final balance =
          _walletBalance ??
          await WalletService.getClientBalanceForSession(
            clientId: effectiveClientId,
            phoneE164: _clientPhoneE164,
          );
      final outstanding = await ClientOutstandingService.getOutstandingAmount(
        effectiveClientId,
      );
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
    try {
      final active = await _firestore.findActiveClientBooking(
        clientId: effectiveClientId,
        clientPhoneE164: _clientPhone != null && _clientPhone!.length >= 8
            ? '+227$_clientPhone'
            : null,
      );
      if (active != null && active.bookingId != null && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Vous avez déjà une course en cours.'),
            backgroundColor: AppTheme.primaryOrange,
          ),
        );
        context.go('/driver-selection/${active.bookingId}');
        return;
      }
    } catch (e) {
      debugPrint('findActiveClientBooking ignoré (confirmation): $e');
    }

    setState(() => _isSubmitting = true);
    try {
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
          'lat': _destinationLocation!.latitude,
          'lng': _destinationLocation!.longitude,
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
            _rideFor == 'other' &&
                _passengerNameController.text.trim().isNotEmpty
            ? _passengerNameController.text.trim()
            : null,
        passengerPhone: _formatPassengerPhoneForBooking(),
      );

      if (!mounted) return;

      final pickupAddr = _pickupController.text.trim().isEmpty
          ? _pickupAddress
          : _pickupController.text.trim();
      final destAddr = _destinationController.text.trim().isEmpty
          ? _destinationAddress
          : _destinationController.text.trim();
      if (_pickupLocation != null) {
        unawaited(
          FrequentPlacesService.recordVisit(
            address: pickupAddr,
            latitude: _pickupLocation!.latitude,
            longitude: _pickupLocation!.longitude,
          ),
        );
      }
      if (_destinationLocation != null) {
        unawaited(
          FrequentPlacesService.recordVisit(
            address: destAddr,
            latitude: _destinationLocation!.latitude,
            longitude: _destinationLocation!.longitude,
          ),
        );
      }

      BookingPublicationDraftStore.set(draftBooking);
      context.push('/driver-selection', extra: draftBooking);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(FirestoreErrorHelper.userFriendlyMessage(e)),
          backgroundColor: AppTheme.errorRed,
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  /// Titre AppBar étape 1 : « Salut {Nom} » (sans prénom).
  String get _step1GreetingTitle {
    final fromWidget = widget.userLastName?.trim() ?? '';
    if (fromWidget.isNotEmpty) return 'Salut $fromWidget';
    final fromSession = _lastNameFromFullName(_clientName);
    if (fromSession.isNotEmpty) return 'Salut $fromSession';
    return 'Salut';
  }

  /// Extrait le nom de famille d’un libellé « Prénom Nom … ».
  static String _lastNameFromFullName(String fullName) {
    final parts = fullName.trim().split(RegExp(r'\s+'));
    if (parts.length <= 1) return '';
    return parts.sublist(1).join(' ').trim();
  }

  @override
  Widget build(BuildContext context) {
    final showBackButton =
        !widget.embeddedInDashboard || _step > 1 || _isDestinationPhase;

    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final appBarBg =
        theme.appBarTheme.backgroundColor ?? theme.scaffoldBackgroundColor;
    final appBarFg =
        theme.appBarTheme.iconTheme?.color ??
        (isDark ? AppTheme.darkAccentYellow : AppTheme.primaryBlack);
    final titleColor =
        theme.appBarTheme.titleTextStyle?.color ??
        (isDark ? Colors.white : AppTheme.primaryBlack);
    final profilePhotoUrl = widget.profilePhotoUrl?.trim();
    final hasProfilePhoto =
        profilePhotoUrl != null && profilePhotoUrl.isNotEmpty;

    return PopScope(
      canPop: !_isDestinationPhase,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        if (_isDestinationPhase) {
          unawaited(_goToPickupPhase());
        }
      },
      child: Scaffold(
        // Étape carte : le clavier / le sheet ne doivent JAMAIS rétrécir GoogleMap
        // (sinon Maps JS déclenche un resize caméra). Overlay uniquement.
        resizeToAvoidBottomInset: _step != 1,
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
                      final next = _step - 1;
                      if (next == 1) {
                        _addressPhase = AddressCapturePhase.destination;
                        _setFormCollapsed(false);
                      }
                      _goToReservationStep(next);
                    } else if (_isDestinationPhase) {
                      unawaited(_goToPickupPhase());
                    } else if (!widget.embeddedInDashboard) {
                      FocusScope.of(context).unfocus();
                      if (mounted) context.pop();
                    }
                  },
                )
              : null,
          title: AnimatedSwitcher(
            duration: _stepTransitionDuration,
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeInCubic,
            child: Text(
              _step == 1
                  ? _step1GreetingTitle
                  : _step == 2
                  ? 'Ir ma koy no?'
                  : 'Confirmer votre course',
              key: ValueKey<int>(_step),
              style: GoogleFonts.poppins(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: titleColor,
              ),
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
              if (widget.onLostItemsHistoryPressed != null)
                IconButton(
                  icon: Icon(Icons.inventory_2_outlined, color: appBarFg),
                  tooltip: 'Historique objets perdus',
                  onPressed: () {
                    HapticFeedbackHelper.light();
                    widget.onLostItemsHistoryPressed!();
                  },
                ),
              const ThemeShortcutButton(),
              IconButton(
                icon: widget.notificationUnreadCount > 0
                    ? Badge(
                        label: Text(
                          widget.notificationUnreadCount > 9
                              ? '9+'
                              : '${widget.notificationUnreadCount}',
                          style: const TextStyle(fontSize: 10),
                        ),
                        child: Icon(
                          Icons.notifications_outlined,
                          color: appBarFg,
                        ),
                      )
                    : Icon(Icons.notifications_outlined, color: appBarFg),
                onPressed: () {
                  HapticFeedbackHelper.light();
                  if (widget.onNotificationsPressed != null) {
                    widget.onNotificationsPressed!();
                  }
                },
              ),
              if (widget.onProfilePressed != null)
                IconButton(
                  tooltip: 'Mon profil',
                  onPressed: () {
                    HapticFeedbackHelper.light();
                    widget.onProfilePressed!();
                  },
                  icon: CircleAvatar(
                    radius: 18,
                    backgroundColor: AppTheme.accentGold.withValues(
                      alpha: 0.25,
                    ),
                    backgroundImage: hasProfilePhoto
                        ? CachedNetworkImageProvider(profilePhotoUrl)
                        : null,
                    child: hasProfilePhoto
                        ? null
                        : Icon(Icons.person, color: appBarFg, size: 22),
                  ),
                ),
            ],
          ],
        ),
        body: _buildReservationFlowBody(),
      ),
    );
  }

  /// Étape 1 reste sous l’écran 2 pendant 320 ms : GoogleMap web
  /// (HtmlElementView) ne peut pas fondre, donc on le recouvre puis on
  /// le démonte. Fade + léger slide uniquement sur 2/3 — zéro package.
  Widget _buildReservationFlowBody() {
    return Stack(
      fit: StackFit.expand,
      children: [
        if (_step == 1 || _keepMapUnderlay)
          Positioned.fill(
            child: IgnorePointer(ignoring: _step != 1, child: _buildStep1()),
          ),
        Positioned.fill(
          child: IgnorePointer(
            ignoring: _step == 1,
            child: AnimatedSwitcher(
              duration: _stepTransitionDuration,
              switchInCurve: Curves.easeOutCubic,
              switchOutCurve: Curves.easeInCubic,
              layoutBuilder: (currentChild, previousChildren) {
                return Stack(
                  fit: StackFit.expand,
                  alignment: Alignment.center,
                  children: <Widget>[...previousChildren, ?currentChild],
                );
              },
              transitionBuilder: (child, animation) {
                final key = child.key;
                final isMapStep = key is ValueKey<int> && key.value == 1;
                if (isMapStep) return child;
                return FadeTransition(
                  opacity: animation,
                  child: SlideTransition(
                    position: Tween<Offset>(
                      begin: const Offset(0, 0.04),
                      end: Offset.zero,
                    ).animate(animation),
                    child: child,
                  ),
                );
              },
              child: _step == 1
                  ? const SizedBox.shrink(key: ValueKey<int>(1))
                  : KeyedSubtree(
                      key: ValueKey<int>(_step),
                      child: _step == 2
                          ? _buildStep2Refonte()
                          : _buildStep3FinalConfirmation(),
                    ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildStep1() {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    // Overlay strict : GoogleMap est Positioned.fill à taille constante.
    // Pickup et destination sont deux routes du Navigator (pages distinctes,
    // liées par l'état parent). Une seule HtmlElementView Maps.
    return Stack(
      fit: StackFit.expand,
      children: [
        Positioned.fill(
          child: MediaQuery.removeViewInsets(
            context: context,
            removeBottom: true,
            child: GoogleMap(
              key: ValueKey('reservation_map_step1_$_mapEpoch'),
              padding: EdgeInsets.zero,
              initialCameraPosition: CameraPosition(
                target: _centerDestination,
                zoom: _isPickupPhase ? _pickupMapZoom : 16.0,
              ),
              markers: _buildStep1Markers(),
              circles: _buildStep1LocationCircles(),
              polylines: _isDestinationPhase ? _routePolylines : {},
              minMaxZoomPreference: const MinMaxZoomPreference(10, 19),
              cameraTargetBounds: CameraTargetBounds(MapBounds.niamey),
              myLocationEnabled: _isMyLocationLayerEnabled && !kIsWeb,
              myLocationButtonEnabled: false,
              zoomControlsEnabled: false,
              webCameraControlEnabled: false,
              webGestureHandling: WebGestureHandling.greedy,
              compassEnabled: false,
              zoomGesturesEnabled: true,
              scrollGesturesEnabled: true,
              tiltGesturesEnabled: false,
              rotateGesturesEnabled: false,
              gestureRecognizers: _kStep1MapGestures,
              mapType: MapType.normal,
              mapToolbarEnabled: false,
              style: isDark
                  ? GoogleMapsConfig.mapStyleDark
                  : (_isWeakConnection
                        ? GoogleMapsConfig.mapStyleEconomy
                        : GoogleMapsConfig.mapStyleDrebaLight),
              onMapCreated: (ctrl) {
                _bindStep1MapController(ctrl);
              },
              onTap: _onMapTap,
              onCameraMoveStarted: _onCameraMoveStarted,
              onCameraMove: _onCameraMove,
              onCameraIdle: _onCameraIdle,
            ),
          ),
        ),
        Align(
          alignment: Alignment.center,
          child: IgnorePointer(
            child: _CenterMapDropPin(
              key: _centerPinKey,
              headColor: theme.colorScheme.onSurface,
              stemColor: AppTheme.primaryOrange,
              tipColor: AppTheme.accentGold,
            ),
          ),
        ),
        Positioned.fill(
          child: Navigator(
            key: _addressNavKey,
            reportsRouteUpdateToEngine: false,
            observers: [_addressNavObserver],
            onGenerateInitialRoutes: (navigator, initialRoute) {
              final routes = <Route<dynamic>>[
                _buildAddressPageRoute(
                  name: _kAddressPickupRoute,
                  phase: AddressCapturePhase.pickup,
                ),
              ];
              if (_addressPhase == AddressCapturePhase.destination) {
                routes.add(
                  _buildAddressPageRoute(
                    name: _kAddressDestinationRoute,
                    phase: AddressCapturePhase.destination,
                  ),
                );
              }
              return routes;
            },
            onGenerateRoute: (settings) {
              if (settings.name == _kAddressDestinationRoute) {
                return _buildAddressPageRoute(
                  name: _kAddressDestinationRoute,
                  phase: AddressCapturePhase.destination,
                );
              }
              return _buildAddressPageRoute(
                name: _kAddressPickupRoute,
                phase: AddressCapturePhase.pickup,
              );
            },
          ),
        ),
      ],
    );
  }

  PageRoute<void> _buildAddressPageRoute({
    required String name,
    required AddressCapturePhase phase,
  }) {
    return PageRouteBuilder<void>(
      settings: RouteSettings(name: name),
      opaque: false,
      fullscreenDialog: false,
      transitionDuration: _stepTransitionDuration,
      reverseTransitionDuration: const Duration(milliseconds: 280),
      pageBuilder: (context, animation, secondaryAnimation) {
        return _buildAddressCapturePage(phase);
      },
      transitionsBuilder: (context, animation, secondaryAnimation, child) {
        if (name == _kAddressPickupRoute) return child;
        final curved = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
          reverseCurve: Curves.easeInCubic,
        );
        return SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(1, 0),
            end: Offset.zero,
          ).animate(curved),
          child: child,
        );
      },
    );
  }

  Widget _buildAddressCapturePage(AddressCapturePhase phase) {
    return Builder(
      builder: (context) {
        final secondary = ModalRoute.of(context)?.secondaryAnimation;
        final chrome = _buildAddressCaptureChrome(phase);
        if (secondary == null) return chrome;
        return AnimatedBuilder(
          animation: secondary,
          builder: (context, child) {
            final t = secondary.value;
            return IgnorePointer(
              ignoring: t > 0.04,
              child: Opacity(opacity: (1.0 - t).clamp(0.0, 1.0), child: child),
            );
          },
          child: chrome,
        );
      },
    );
  }

  Widget _buildAddressCaptureChrome(AddressCapturePhase phase) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final sheetBg = isDark ? AppTheme.darkSurfaceContainer : Colors.white;
    final cardBg = isDark ? AppTheme.darkCard : Colors.white;
    final isPickup = phase == AddressCapturePhase.pickup;
    return Stack(
      fit: StackFit.expand,
      children: [
        if (widget.embeddedInDashboard || _lastPickupAccuracy != null)
          Positioned(
            top: 10,
            left: 0,
            right: 0,
            child: PointerInterceptor(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (widget.embeddedInDashboard)
                    const FrequentPlaceSuggestionBanner(),
                  if (_lastPickupAccuracy != null)
                    Padding(
                      padding: EdgeInsets.only(
                        left: 14,
                        top: widget.embeddedInDashboard ? 8 : 0,
                      ),
                      child: IgnorePointer(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 7,
                          ),
                          decoration: BoxDecoration(
                            color: cardBg.withValues(alpha: 0.96),
                            borderRadius: BorderRadius.circular(24),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(
                                  alpha: isDark ? 0.28 : 0.10,
                                ),
                                blurRadius: 14,
                                offset: const Offset(0, 3),
                              ),
                            ],
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.gps_fixed_rounded,
                                size: 13,
                                color: isDark
                                    ? AppTheme.darkTextSecondary
                                    : AppTheme.grey600,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                _isPickupAccuracyRefining &&
                                        _lastPickupAccuracy! >
                                            _goodAccuracyMeters
                                    ? 'Précision ±${_lastPickupAccuracy!.round()} m · affinage…'
                                    : 'Précision ±${_lastPickupAccuracy!.round()} m',
                                style: GoogleFonts.poppins(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  letterSpacing: 0.1,
                                  color: theme.colorScheme.onSurface,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: ValueListenableBuilder<bool>(
            valueListenable: _sheetCollapsedFor(phase),
            builder: (context, collapsed, _) {
              final keyboardInset = MediaQuery.viewInsetsOf(context).bottom;
              final screenHeight = MediaQuery.sizeOf(context).height;
              final collapsedMax =
                  ((isPickup && _canProceedFromPickup) ||
                      (!isPickup && _canProceedToStep2))
                  ? 0.38
                  : 0.28;
              return Padding(
                padding: EdgeInsets.only(bottom: keyboardInset),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Align(
                      alignment: Alignment.centerRight,
                      child: Padding(
                        padding: const EdgeInsets.only(right: 14, bottom: 10),
                        child: MapOverlayInterceptor(
                          borderRadius: BorderRadius.circular(22),
                          child: Container(
                            decoration: BoxDecoration(
                              color: cardBg,
                              shape: BoxShape.circle,
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(
                                    alpha: isDark ? 0.35 : 0.14,
                                  ),
                                  blurRadius: 16,
                                  offset: const Offset(0, 4),
                                ),
                              ],
                            ),
                            child: Material(
                              color: Colors.transparent,
                              child: InkWell(
                                customBorder: const CircleBorder(),
                                onTap: _isMyPositionLoading
                                    ? null
                                    : () {
                                        HapticFeedbackHelper.light();
                                        if (isPickup) {
                                          _useMyLocationForPickup();
                                        } else {
                                          unawaited(
                                            _useMyLocationForDestination(),
                                          );
                                        }
                                      },
                                child: SizedBox(
                                  width: 44,
                                  height: 44,
                                  child: _isMyPositionLoading
                                      ? const Padding(
                                          padding: EdgeInsets.all(12),
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                            color: AppTheme.primaryOrange,
                                          ),
                                        )
                                      : Icon(
                                          Icons.my_location_rounded,
                                          color: AppTheme.primaryOrange,
                                          size: 22,
                                        ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(28),
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(
                              alpha: isDark ? 0.40 : 0.12,
                            ),
                            blurRadius: 24,
                            offset: const Offset(0, -6),
                          ),
                        ],
                      ),
                      child: ClipRRect(
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(28),
                        ),
                        child: MapOverlayInterceptor(
                          borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(28),
                          ),
                          child: ColoredBox(
                            color: sheetBg,
                            child: AnimatedSize(
                              duration: const Duration(milliseconds: 220),
                              curve: Curves.easeOutCubic,
                              alignment: Alignment.bottomCenter,
                              child: ConstrainedBox(
                                constraints: BoxConstraints(
                                  maxHeight:
                                      screenHeight *
                                      (collapsed ? collapsedMax : 0.52),
                                ),
                                child: AnimatedSwitcher(
                                  duration: const Duration(milliseconds: 220),
                                  switchInCurve: Curves.easeOutCubic,
                                  switchOutCurve: Curves.easeInCubic,
                                  child: collapsed
                                      ? KeyedSubtree(
                                          key: ValueKey('collapsed_$phase'),
                                          child: _buildCollapsedForm(phase),
                                        )
                                      : KeyedSubtree(
                                          key: ValueKey('expanded_$phase'),
                                          child: SingleChildScrollView(
                                            child: _buildExpandedForm(phase),
                                          ),
                                        ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildCollapsedForm(AddressCapturePhase phase) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final secondaryColor = isDark
        ? AppTheme.darkTextSecondary
        : AppTheme.grey600;
    final fieldBg = isDark ? AppTheme.darkCard : const Color(0xFFF3F3F3);

    final hp = ResponsiveHelper.horizontalPadding(context);
    final vp = ResponsiveHelper.verticalPadding(context);
    final bodySize = ResponsiveHelper.bodyFontSize(context);
    final iconSize = ResponsiveHelper.iconSize(context);
    final sp = ResponsiveHelper.spacing(context);
    final isPickup = phase == AddressCapturePhase.pickup;
    final hasValue = isPickup
        ? (_pickupAddress.isNotEmpty || _pickupLocation != null)
        : (_destinationAddress.isNotEmpty || _destinationLocation != null);
    final label = isPickup
        ? (_pickupAddress.isNotEmpty
              ? _pickupAddress
              : AddressCaptureCopy.collapsedPlaceholder(phase))
        : (_destinationAddress.isNotEmpty
              ? _destinationAddress
              : (_destinationLocation != null
                    ? 'Choisir sur la carte'
                    : AddressCaptureCopy.collapsedPlaceholder(phase)));
    final showContinue = isPickup ? _canProceedFromPickup : _canProceedToStep2;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        hp,
        10,
        hp,
        MediaQuery.of(context).padding.bottom + vp,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              HapticFeedbackHelper.light();
              _expandAddressSheet(phase);
            },
            child: Padding(
              padding: const EdgeInsets.fromLTRB(28, 8, 28, 14),
              child: Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: isDark ? AppTheme.darkBorder : AppTheme.grey300,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
            ),
          ),
          Material(
            color: fieldBg,
            borderRadius: BorderRadius.circular(16),
            child: InkWell(
              onTap: () {
                HapticFeedbackHelper.light();
                _expandAddressSheet(phase);
              },
              borderRadius: BorderRadius.circular(16),
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: sp + 2,
                  vertical: sp + 4,
                ),
                child: Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: isDark
                            ? AppTheme.darkSurfaceContainer
                            : Colors.white,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.search_rounded,
                        color: hasValue
                            ? AppTheme.accentGold
                            : (isDark
                                  ? AppTheme.darkTextSecondary
                                  : AppTheme.grey700),
                        size: iconSize,
                      ),
                    ),
                    SizedBox(width: sp),
                    Expanded(
                      child: Text(
                        label,
                        style: GoogleFonts.poppins(
                          fontSize: bodySize + 2,
                          fontWeight: FontWeight.w600,
                          color: hasValue
                              ? theme.colorScheme.onSurface
                              : secondaryColor,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Icon(
                      Icons.keyboard_arrow_up_rounded,
                      color: secondaryColor,
                      size: iconSize + 2,
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (showContinue) ...[
            SizedBox(height: sp + 2),
            _buildAddressContinueButton(phase),
          ],
        ],
      ),
    );
  }

  Widget _buildAddressContinueButton(AddressCapturePhase phase) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final hp = ResponsiveHelper.horizontalPadding(context);
    final vp = ResponsiveHelper.verticalPadding(context);
    final sp = ResponsiveHelper.spacing(context);
    final bodySize = ResponsiveHelper.bodyFontSize(context);
    final iconSize = ResponsiveHelper.iconSize(context);
    final isPickup = phase == AddressCapturePhase.pickup;
    final enabled = isPickup
        ? _canProceedFromPickup && !_isMyPositionLoading
        : !(_isLoadingAddress || _isCalculatingRoute || !_canProceedToStep2);
    final bg = isDark ? Colors.white : AppTheme.primaryBlack;
    final fg = isDark ? AppTheme.primaryBlack : Colors.white;
    final label = AddressCaptureCopy.continueLabel(phase);

    return SizedBox(
      height: ResponsiveHelper.primaryButtonHeight(context) + 2,
      width: double.infinity,
      child: ElevatedButton(
        onPressed: enabled
            ? () {
                HapticFeedbackHelper.medium();
                if (isPickup) {
                  _goToDestinationPhase();
                } else {
                  _goToStep2();
                }
              }
            : null,
        style: ElevatedButton.styleFrom(
          backgroundColor: bg,
          foregroundColor: fg,
          disabledBackgroundColor: isDark
              ? AppTheme.darkBorder
              : AppTheme.grey300,
          disabledForegroundColor: isDark
              ? AppTheme.darkTextTertiary
              : AppTheme.grey500,
          elevation: 0,
          padding: EdgeInsets.symmetric(horizontal: hp, vertical: vp),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
        child: !isPickup && _isCalculatingRoute
            ? Row(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: iconSize,
                    height: iconSize,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      valueColor: AlwaysStoppedAnimation<Color>(fg),
                    ),
                  ),
                  SizedBox(width: sp),
                  Text(
                    'Calcul du trajet...',
                    style: GoogleFonts.poppins(
                      fontSize: bodySize + 1,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.2,
                      color: fg,
                    ),
                  ),
                ],
              )
            : Text(
                label,
                style: GoogleFonts.poppins(
                  fontSize: bodySize + 2,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.2,
                  color: enabled ? fg : null,
                ),
              ),
      ),
    );
  }

  Widget _buildExpandedForm(AddressCapturePhase phase) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cardBg = isDark ? AppTheme.darkCard : Colors.white;
    final fieldBg = isDark ? const Color(0xFF252525) : const Color(0xFFF3F3F3);
    final borderColor = isDark ? AppTheme.darkBorder : AppTheme.grey200;
    final secondaryColor = isDark
        ? AppTheme.darkTextSecondary
        : AppTheme.grey600;
    final tertiaryColor = isDark ? AppTheme.darkTextTertiary : AppTheme.grey500;

    final hp = ResponsiveHelper.horizontalPadding(context);
    final vp = ResponsiveHelper.verticalPadding(context);
    final sp = ResponsiveHelper.spacing(context);
    final titleSize = ResponsiveHelper.subtitleFontSize(context);
    final bodySize = ResponsiveHelper.bodyFontSize(context);
    final iconSize = ResponsiveHelper.iconSize(context);
    final isPickup = phase == AddressCapturePhase.pickup;
    final controller = isPickup ? _pickupController : _destinationController;
    final focusNode = isPickup ? _pickupFocusNode : _destinationFocusNode;
    final showSuggestions = isPickup
        ? _showPickupSuggestions
        : _showDestinationSuggestions;
    final suggestions = isPickup ? _pickupSuggestions : _destinationSuggestions;
    final sheetTitle = AddressCaptureCopy.title(phase);
    return Padding(
      padding: EdgeInsets.fromLTRB(
        hp,
        10,
        hp,
        MediaQuery.of(context).padding.bottom + vp * 1.5,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Stack(
            alignment: Alignment.center,
            children: [
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  HapticFeedbackHelper.light();
                  _collapseAddressSheetFromUser(phase);
                },
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(28, 8, 28, 10),
                  child: Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: isDark ? AppTheme.darkBorder : AppTheme.grey300,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                  ),
                ),
              ),
              Align(
                alignment: Alignment.centerRight,
                child: Material(
                  color: fieldBg,
                  shape: const CircleBorder(),
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: () {
                      HapticFeedbackHelper.light();
                      _collapseAddressSheetFromUser(phase);
                    },
                    child: Padding(
                      padding: const EdgeInsets.all(8),
                      child: Icon(
                        Icons.keyboard_arrow_down_rounded,
                        color: secondaryColor,
                        size: iconSize + 2,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          if (sheetTitle.isNotEmpty)
            Text(
              sheetTitle,
              style: GoogleFonts.poppins(
                fontSize: titleSize + 1,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.2,
                color: Theme.of(context).colorScheme.onSurface,
              ),
            ),
          if (AddressCaptureCopy.subtitle(phase).isNotEmpty) ...[
            SizedBox(height: sp * 0.35),
            Text(
              AddressCaptureCopy.subtitle(phase),
              style: GoogleFonts.poppins(
                fontSize: bodySize,
                fontWeight: FontWeight.w500,
                height: 1.35,
                color: secondaryColor,
              ),
            ),
          ],
          if (!isPickup &&
              (_pickupAddress.isNotEmpty || _pickupLocation != null)) ...[
            SizedBox(height: sp * 0.6),
            Text(
              AddressCaptureCopy.pickupSummary(
                _pickupAddress.isNotEmpty ? _pickupAddress : 'Ma position',
              ),
              style: GoogleFonts.poppins(
                fontSize: bodySize - 0.5,
                fontWeight: FontWeight.w600,
                color: tertiaryColor,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
          SizedBox(height: sp),
          Container(
            decoration: BoxDecoration(
              color: fieldBg,
              borderRadius: BorderRadius.circular(22),
            ),
            padding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
            child: Row(
              children: [
                Icon(
                  Icons.search_rounded,
                  color: tertiaryColor,
                  size: iconSize + 2,
                ),
                SizedBox(width: sp * 0.7),
                Expanded(
                  child: TextField(
                    controller: controller,
                    focusNode: focusNode,
                    textInputAction: TextInputAction.done,
                    onTap: isPickup
                        ? _onPickupFieldTap
                        : _onDestinationFieldTap,
                    onChanged: (v) {
                      if (isPickup) {
                        if (v.trim() != _pickupAddress.trim()) {
                          setState(() {
                            _invalidatePickupConfirmation();
                            _pickupCoordsLocked = false;
                            _pickupFromMyPosition = false;
                            _invalidatePriceQuote();
                          });
                        }
                        _searchPickup(v);
                      } else if (v.trim() != _destinationAddress.trim()) {
                        setState(() {
                          _destinationCoordsLocked = false;
                          _invalidatePriceQuote();
                        });
                        _searchDestination(v);
                      }
                    },
                    onSubmitted: (_) {
                      FocusScope.of(context).unfocus();
                      if (isPickup) {
                        _geocodePickupFromField();
                      } else {
                        _geocodeDestinationFromField();
                      }
                    },
                    decoration: InputDecoration(
                      hintText: _isVoiceListening
                          ? AddressCaptureCopy.listeningHint()
                          : AddressCaptureCopy.fieldHint(phase),
                      isDense: true,
                      border: InputBorder.none,
                      contentPadding: const EdgeInsets.symmetric(vertical: 12),
                      hintStyle: GoogleFonts.poppins(
                        fontSize: bodySize + 1,
                        fontWeight: FontWeight.w500,
                        color: tertiaryColor,
                      ),
                    ),
                    style: GoogleFonts.poppins(
                      fontSize: bodySize + 1,
                      fontWeight: FontWeight.w600,
                      height: 1.2,
                      color: theme.colorScheme.onSurface,
                    ),
                  ),
                ),
                AddressVoiceMicButton(
                  listening: _isVoiceListening,
                  onPressed: _toggleVoiceInput,
                ),
              ],
            ),
          ),
          if (isPickup && showSuggestions)
            _buildAddressSuggestionPanel(
              cardBg: cardBg,
              fieldBg: fieldBg,
              borderColor: borderColor,
              secondaryColor: secondaryColor,
              tertiaryColor: tertiaryColor,
              loading: _isSearchingPickup,
              suggestions: suggestions,
              onSelect: _selectPickupSuggestion,
            ),
          if (_isLoadingAddress)
            Padding(
              padding: const EdgeInsets.only(top: 10),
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
                      fontWeight: FontWeight.w500,
                      color: secondaryColor,
                    ),
                  ),
                ],
              ),
            ),
          if (!isPickup && showSuggestions && suggestions.isNotEmpty)
            _buildAddressSuggestionPanel(
              cardBg: cardBg,
              fieldBg: fieldBg,
              borderColor: borderColor,
              secondaryColor: secondaryColor,
              tertiaryColor: tertiaryColor,
              loading: false,
              suggestions: suggestions,
              onSelect: _selectDestinationSuggestion,
            ),
          SizedBox(height: sp + 2),
          Text(
            AddressCaptureCopy.suggestionsTitle(),
            style: GoogleFonts.poppins(
              fontSize: bodySize + 1,
              fontWeight: FontWeight.w700,
              color: theme.colorScheme.onSurface,
            ),
          ),
          SizedBox(height: sp * 0.7),
          HomeWorkShortcutChips(
            onPlaceSelected: _applyShortcutPlace,
            onAddPlace: _onAddHomeWorkPlace,
          ),
          SizedBox(height: sp + 2),
          _buildAddressContinueButton(phase),
        ],
      ),
    );
  }

  Widget _buildAddressSuggestionPanel({
    required Color cardBg,
    required Color fieldBg,
    required Color borderColor,
    required Color secondaryColor,
    required Color tertiaryColor,
    required bool loading,
    required List<AddressSuggestion> suggestions,
    required void Function(AddressSuggestion) onSelect,
  }) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return Container(
      margin: const EdgeInsets.only(top: 10),
      constraints: const BoxConstraints(maxHeight: 180),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderColor.withValues(alpha: 0.7)),
        boxShadow: isDark
            ? null
            : [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.05),
                  blurRadius: 12,
                  offset: const Offset(0, 3),
                ),
              ],
      ),
      child: loading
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
                      fontWeight: FontWeight.w500,
                      color: secondaryColor,
                    ),
                  ),
                ],
              ),
            )
          : suggestions.isEmpty
          ? Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                'Aucun résultat',
                style: GoogleFonts.poppins(fontSize: 14, color: tertiaryColor),
              ),
            )
          : ListView.separated(
              shrinkWrap: true,
              itemCount: suggestions.length,
              separatorBuilder: (_, _) => Divider(
                height: 1,
                indent: 56,
                color: borderColor.withValues(alpha: 0.7),
              ),
              itemBuilder: (_, i) {
                final s = suggestions[i];
                return InkWell(
                  onTap: () => onSelect(s),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: fieldBg,
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            Icons.place_outlined,
                            size: 18,
                            color: secondaryColor,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            s.address,
                            style: GoogleFonts.poppins(
                              fontSize: 14,
                              fontWeight: FontWeight.w500,
                              color: theme.colorScheme.onSurface,
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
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
    final subtitleColor = isDark
        ? AppTheme.darkTextSecondary
        : AppTheme.grey500;
    final activeBg = isDark ? AppTheme.darkCard : Colors.white;
    final segmentedBg = isDark
        ? AppTheme.darkSurfaceContainer
        : AppTheme.grey200.withOpacity(0.5);
    final labelColor = isDark ? AppTheme.darkTextSecondary : AppTheme.grey700;
    final secondaryColor = isDark
        ? AppTheme.darkTextSecondary
        : AppTheme.grey600;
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
                                color: AppTheme.primaryOrange,
                              ),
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
                              labelStyle: GoogleFonts.poppins(
                                color: labelColor,
                              ),
                              hintStyle: GoogleFonts.poppins(
                                color: tertiaryColor,
                              ),
                              prefixIcon: Icon(
                                Icons.person_outline,
                                color: secondaryColor,
                              ),
                            ),
                            style: GoogleFonts.poppins(
                              color: theme.colorScheme.onSurface,
                            ),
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
                              labelStyle: GoogleFonts.poppins(
                                color: labelColor,
                              ),
                              hintStyle: GoogleFonts.poppins(
                                color: tertiaryColor,
                              ),
                              prefixIcon: Icon(
                                Icons.phone_outlined,
                                color: secondaryColor,
                              ),
                            ),
                            style: GoogleFonts.poppins(
                              color: theme.colorScheme.onSurface,
                            ),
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
                          priceFcfa:
                              _categoryPrices['simple'] ??
                              (_taxiCategory == 'simple'
                                  ? _estimatedPrice
                                  : null),
                          etaMinutes: _categoryEtaMinutes['simple'],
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
                          priceFcfa:
                              _categoryPrices['standard'] ??
                              (_taxiCategory == 'standard'
                                  ? _estimatedPrice
                                  : null),
                          etaMinutes: _categoryEtaMinutes['standard'],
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
                          priceFcfa:
                              _categoryPrices['vip'] ??
                              (_taxiCategory == 'vip' ? _estimatedPrice : null),
                          etaMinutes: _categoryEtaMinutes['vip'],
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: sp * 0.8),
                  Text(
                    'Tarif estimé · majoration nuit 00h–05h',
                    style: GoogleFonts.poppins(
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                      color: isDark
                          ? AppTheme.darkTextTertiary
                          : AppTheme.grey500,
                    ),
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
                  SizedBox(height: sp * 0.9),
                  _buildPaymentMethodsPillTray(
                    cardBg: cardBg,
                    borderColor: borderColor,
                    isDark: isDark,
                    segmentedBg: segmentedBg,
                  ),
                  if (_paymentMethod == 'wallet') ...[
                    SizedBox(height: sp * 0.7),
                    _buildPaymentWalletMeta(
                      subtitle: _walletBalanceLabel(),
                      warningText: _step2WalletWarningText(),
                      isDark: isDark,
                    ),
                  ],
                  if (_outstandingAmount > 0) ...[
                    SizedBox(height: sp * 0.8),
                    OutstandingRegularizationBanner(
                      amountFcfa: _outstandingAmount,
                      clientId: _clientId,
                      phoneE164: _clientPhoneE164,
                      compact: true,
                      onPaid: () async {
                        final id = _clientId ?? _clientPhone;
                        if (id != null) await _refreshWalletBalance(id);
                      },
                    ),
                  ],
                  // Portefeuille uniquement : choix compact sur une ligne.
                  if (_paymentMethod == 'wallet') ...[
                    SizedBox(height: sp * 1.1),
                    _buildPaymentTimingInlineRow(
                      cardBg: cardBg,
                      borderColor: borderColor,
                      isDark: isDark,
                      sectionTitleColor: sectionTitleColor,
                    ),
                  ],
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
    double? priceFcfa,
    int? etaMinutes,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final normalizedServiceType = serviceType.toLowerCase();
    final vehicleScale = normalizedServiceType == 'simple' ? 1.16 : 1.10;
    final passiveBorderColor = isDark ? AppTheme.darkBorder : AppTheme.grey200;
    final passiveTextColor = isDark
        ? AppTheme.darkTextSecondary
        : AppTheme.grey700;
    final passiveSubtextColor = isDark
        ? AppTheme.darkTextTertiary
        : AppTheme.grey500;
    return InkWell(
      onTap: () async {
        if (_taxiCategory == value) return;
        HapticFeedbackHelper.selection();
        setState(() => _taxiCategory = value);
        await _calculateRouteAndPrice();
        if (mounted) {
          setState(() => _categoryPrices[value] = _estimatedPrice);
        }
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
                  ),
                ]
              : null,
        ),
        child: Column(
          children: [
            SizedBox(
              width: 54,
              height: 54,
              child: Transform.scale(
                scale: vehicleScale,
                child: DrebaVehicleImage(
                  serviceType: serviceType,
                  width: 54,
                  height: 54,
                  fallbackColor: accentColor,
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
            if (priceFcfa != null) ...[
              const SizedBox(height: 4),
              Text(
                '${priceFcfa.toStringAsFixed(0)} F',
                style: GoogleFonts.poppins(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  color: selected ? accentColor : passiveTextColor,
                ),
              ),
            ] else if (_isLoadingCategoryEstimates) ...[
              const SizedBox(height: 6),
              SizedBox(
                width: 14,
                height: 14,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: accentColor.withOpacity(0.7),
                ),
              ),
            ],
            if (etaMinutes != null) ...[
              const SizedBox(height: 2),
              Text(
                '~$etaMinutes min',
                style: GoogleFonts.poppins(
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.primaryOrange,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// Pastille sélectionnée : noir en light, orange en dark.
  Color _selectedPillBg(bool isDark) =>
      isDark ? AppTheme.primaryOrange : AppTheme.primaryBlack;

  Color _selectedPillShadow(bool isDark) => isDark
      ? AppTheme.primaryOrange.withValues(alpha: 0.28)
      : Colors.black.withValues(alpha: 0.18);

  Widget _buildPaymentTimingChip({
    required String value,
    required String title,
    required String subtitle,
    required bool selected,
    required Color cardBg,
    required Color borderColor,
    VoidCallback? onTapOverride,
    bool pillStyle = false,
    bool compact = false,
  }) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final radius = pillStyle ? 999.0 : 12.0;
    final selectedBg = _selectedPillBg(isDark);
    final selectedFg = Colors.white;
    final idleFg = isDark ? AppTheme.darkTextSecondary : AppTheme.grey800;

    return InkWell(
      onTap:
          onTapOverride ??
          () {
            if (_paymentTiming == value) return;
            HapticFeedbackHelper.selection();
            setState(() => _paymentTiming = value);
          },
      borderRadius: BorderRadius.circular(radius),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOutCubic,
        padding: EdgeInsets.symmetric(
          horizontal: compact
              ? (ResponsiveHelper.isVerySmallScreen(context) ? 6 : 10)
              : 12,
          vertical: compact
              ? (ResponsiveHelper.isVerySmallScreen(context) ? 8 : 9)
              : 12,
        ),
        alignment: compact ? Alignment.center : null,
        constraints: compact ? const BoxConstraints(minHeight: 36) : null,
        decoration: BoxDecoration(
          color: selected
              ? (pillStyle
                    ? selectedBg
                    : AppTheme.primaryOrange.withValues(alpha: 0.12))
              : cardBg,
          borderRadius: BorderRadius.circular(radius),
          border: Border.all(
            color: selected
                ? (pillStyle ? selectedBg : AppTheme.primaryOrange)
                : borderColor,
            width: selected && !pillStyle ? 2 : (selected ? 0 : 1),
          ),
          boxShadow: selected && pillStyle && !compact
              ? [
                  BoxShadow(
                    color: _selectedPillShadow(isDark),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ]
              : null,
        ),
        child: pillStyle
            ? (compact
                  ? Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          value == 'now'
                              ? Icons.flash_on_rounded
                              : Icons.schedule_rounded,
                          size: ResponsiveHelper.isVerySmallScreen(context)
                              ? 13
                              : 14,
                          color: selected ? selectedFg : AppTheme.grey600,
                        ),
                        const SizedBox(width: 5),
                        Flexible(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              title,
                              textAlign: TextAlign.center,
                              maxLines: 1,
                              softWrap: false,
                              style: GoogleFonts.poppins(
                                fontSize:
                                    ResponsiveHelper.isVerySmallScreen(context)
                                    ? 11.5
                                    : 12.5,
                                fontWeight: FontWeight.w700,
                                height: 1.1,
                                color: selected ? selectedFg : idleFg,
                              ),
                            ),
                          ),
                        ),
                      ],
                    )
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          value == 'now'
                              ? Icons.flash_on_rounded
                              : Icons.schedule_rounded,
                          size: 18,
                          color: selected ? selectedFg : AppTheme.grey600,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          title,
                          textAlign: TextAlign.center,
                          style: GoogleFonts.poppins(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: selected ? selectedFg : idleFg,
                          ),
                        ),
                        if (subtitle.trim().isNotEmpty)
                          Text(
                            subtitle,
                            textAlign: TextAlign.center,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.poppins(
                              fontSize: 10.5,
                              color: selected
                                  ? Colors.white.withValues(alpha: 0.9)
                                  : AppTheme.grey600,
                            ),
                          ),
                      ],
                    ))
            : Row(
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
                    const Icon(
                      Icons.check_circle,
                      color: AppTheme.primaryOrange,
                    ),
                ],
              ),
      ),
    );
  }

  /// Ligne compacte responsive : « Quand payer ? » + [À la fin] [Maintenant].
  Widget _buildPaymentTimingInlineRow({
    required Color cardBg,
    required Color borderColor,
    required bool isDark,
    required Color sectionTitleColor,
  }) {
    final verySmall = ResponsiveHelper.isVerySmallScreen(context);
    final titleStyle = GoogleFonts.poppins(
      fontSize: verySmall ? 12.5 : 13.5,
      fontWeight: FontWeight.w700,
      color: sectionTitleColor,
      height: 1.15,
    );
    final chips = Row(
      children: [
        Expanded(
          child: _buildPaymentTimingChip(
            value: 'after',
            title: 'À la fin',
            subtitle: '',
            selected: _paymentTiming == 'after',
            cardBg: cardBg,
            borderColor: borderColor,
            pillStyle: true,
            compact: true,
          ),
        ),
        SizedBox(width: verySmall ? 5 : 6),
        Expanded(
          child: _buildPaymentTimingChip(
            value: 'now',
            title: 'Maintenant',
            subtitle: '',
            selected: _paymentTiming == 'now',
            cardBg: cardBg,
            borderColor: borderColor,
            pillStyle: true,
            compact: true,
          ),
        ),
      ],
    );

    // Écrans étroits : titre au-dessus pour laisser toute la largeur aux pastilles.
    if (verySmall) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Quand payer ?', style: titleStyle),
          const SizedBox(height: 8),
          chips,
        ],
      );
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Flexible(
          flex: 0,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 118),
            child: Text(
              'Quand payer ?',
              style: titleStyle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(child: chips),
      ],
    );
  }

  /// Métadonnées portefeuille (solde / alerte) sous les pastilles — UI only.
  Widget _buildPaymentWalletMeta({
    required String subtitle,
    String? warningText,
    required bool isDark,
  }) {
    final metaColor = isDark ? AppTheme.darkTextSecondary : AppTheme.grey600;
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            subtitle,
            style: GoogleFonts.poppins(
              fontSize: 12.5,
              fontWeight: FontWeight.w500,
              color: metaColor,
            ),
          ),
          if (warningText != null && warningText.isNotEmpty) ...[
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: AppTheme.errorRed.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: AppTheme.errorRed.withValues(alpha: 0.28),
                ),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.warning_amber_rounded,
                    size: 16,
                    color: AppTheme.errorRed,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      warningText,
                      style: GoogleFonts.poppins(
                        fontSize: 12,
                        color: AppTheme.errorRed,
                        fontWeight: FontWeight.w600,
                        height: 1.25,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// Plateau pastilles paiement — grille 2×2 bien visible et aérée.
  Widget _buildPaymentMethodsPillTray({
    required Color cardBg,
    required Color borderColor,
    required bool isDark,
    required Color segmentedBg,
    Future<void> Function(String value)? onPick,
  }) {
    final items = <({String value, String title, IconData icon})>[
      (
        value: 'wallet',
        title: 'Portefeuille',
        icon: Icons.account_balance_wallet_rounded,
      ),
      (value: 'cash', title: 'Espèces', icon: Icons.payments_rounded),
      (value: 'nita', title: 'NITA', icon: Icons.account_balance_rounded),
      (value: 'amana', title: 'AMANA', icon: Icons.send_to_mobile_rounded),
    ];

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: segmentedBg,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: borderColor.withValues(alpha: isDark ? 0.7 : 0.85),
        ),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final gap = 8.0;
          final cols = constraints.maxWidth >= 520 ? 4 : 2;
          final tileW = (constraints.maxWidth - gap * (cols - 1)) / cols;
          return Wrap(
            spacing: gap,
            runSpacing: gap,
            children: [
              for (final item in items)
                SizedBox(
                  width: tileW,
                  child: _buildStep2RefontePaymentTile(
                    value: item.value,
                    title: item.title,
                    icon: item.icon,
                    selected: _paymentMethod == item.value,
                    cardBg: cardBg,
                    borderColor: borderColor,
                    expand: true,
                    onTapOverride: onPick == null
                        ? null
                        : () => onPick(item.value),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  /// Pastille mode de paiement — sélection noir (light) / orange (dark).
  Widget _buildStep2RefontePaymentTile({
    required String value,
    required String title,
    required IconData icon,
    required bool selected,
    required Color cardBg,
    required Color borderColor,
    bool expand = false,
    VoidCallback? onTapOverride,
  }) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final selectedBg = _selectedPillBg(isDark);
    final selectedFg = Colors.white;
    final idleFg = isDark ? AppTheme.darkTextSecondary : AppTheme.grey800;
    final idleIcon = isDark ? AppTheme.darkTextTertiary : AppTheme.grey600;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTapOverride ?? () => _selectPaymentMethod(value),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOutCubic,
          width: expand ? double.infinity : null,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          decoration: BoxDecoration(
            color: selected ? selectedBg : cardBg,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: selected
                  ? selectedBg
                  : borderColor.withValues(alpha: isDark ? 0.9 : 1),
              width: selected ? 0 : 1,
            ),
            boxShadow: selected
                ? [
                    BoxShadow(
                      color: _selectedPillShadow(isDark),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ]
                : null,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
            children: [
              Icon(icon, size: 18, color: selected ? selectedFg : idleIcon),
              const SizedBox(width: 7),
              Flexible(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: GoogleFonts.poppins(
                    fontSize: 13,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                    color: selected ? selectedFg : idleFg,
                    height: 1.1,
                  ),
                ),
              ),
              if (selected) ...[
                const SizedBox(width: 5),
                const Icon(Icons.check_rounded, size: 16, color: Colors.white),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStep3FinalConfirmation() {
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
              child: SizedBox(height: 165, child: _buildConfirmationTripMap()),
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(
                hp,
                0,
                hp,
                safeBottom + bottomNavOffset + vp,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _step4RouteTile(
                    marker: MapUberStyleHelper.clientLocationGlyph(),
                    title: 'Départ',
                    value: pickupText.isEmpty ? 'Non défini' : pickupText,
                    borderColor: borderColor,
                    cardBg: cardBg,
                  ),
                  SizedBox(height: sp * 0.8),
                  _step4RouteTile(
                    marker: MapUberStyleHelper.selectionPinGlyph(dark: isDark),
                    title: 'Destination',
                    value: destinationText.isEmpty
                        ? 'Non définie'
                        : destinationText,
                    borderColor: borderColor,
                    cardBg: cardBg,
                  ),
                  if (_rideFor == 'other') ...[
                    SizedBox(height: sp * 0.8),
                    _buildStep3PassengerBubbles(),
                  ],
                  SizedBox(height: sp),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: isDark
                          ? AppTheme.darkSurfaceContainer
                          : AppTheme.grey50,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: borderColor),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Icon(Icons.schedule, size: 15, color: mutedColor),
                            const SizedBox(width: 4),
                            Text(
                              _estimatedDuration != null
                                  ? '$_estimatedDuration min'
                                  : '--',
                              style: GoogleFonts.poppins(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: mutedColor,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Icon(Icons.straighten, size: 15, color: mutedColor),
                            const SizedBox(width: 4),
                            Text(
                              _estimatedDistance != null
                                  ? '${_estimatedDistance!.toStringAsFixed(1)} km'
                                  : '--',
                              style: GoogleFonts.poppins(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: mutedColor,
                              ),
                            ),
                            const Spacer(),
                            Text(
                              _estimatedPrice != null
                                  ? '${_estimatedPrice!.toStringAsFixed(0)} FCFA'
                                  : '--',
                              style: GoogleFonts.poppins(
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                                color: theme.colorScheme.onSurface,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Material(
                          color: Colors.transparent,
                          child: InkWell(
                            onTap: _paymentMethod == 'wallet'
                                ? _editConfirmationPaymentTiming
                                : null,
                            borderRadius: BorderRadius.circular(8),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 2),
                              child: Row(
                                children: [
                                  Icon(
                                    _paymentTiming == 'now'
                                        ? Icons.bolt_rounded
                                        : Icons.schedule_outlined,
                                    size: 14,
                                    color: AppTheme.primaryOrange,
                                  ),
                                  const SizedBox(width: 4),
                                  Expanded(
                                    child: Text(
                                      _paymentTimingLabel,
                                      style: GoogleFonts.poppins(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                        color: theme.colorScheme.onSurface,
                                      ),
                                    ),
                                  ),
                                  if (_paymentMethod == 'wallet')
                                    Icon(
                                      Icons.chevron_right_rounded,
                                      size: 18,
                                      color: mutedColor,
                                    ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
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
                          iconWidget: SizedBox(
                            width: 18,
                            height: 18,
                            child: Transform.scale(
                              scale: _taxiCategory == 'simple' ? 1.16 : 1.10,
                              child: DrebaVehicleImage(
                                serviceType:
                                    _categoryServiceTypes[_taxiCategory] ??
                                    _taxiCategory.toUpperCase(),
                                width: 18,
                                height: 18,
                                fallbackIconSize: 14,
                                fallbackColor: AppTheme.primaryOrange,
                              ),
                            ),
                          ),
                          label: 'Catégorie',
                          value: _taxiCategory == 'simple'
                              ? 'Simple'
                              : _taxiCategory == 'standard'
                              ? 'Standard'
                              : _taxiCategory == 'vip'
                              ? 'VIP'
                              : _taxiCategory.toUpperCase(),
                          cardBg: cardBg,
                          borderColor: borderColor,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: _step4DetailCard(
                          iconWidget: Icon(
                            _paymentMethodIcon(),
                            color: AppTheme.primaryOrange,
                            size: 14,
                          ),
                          label: 'Paiement',
                          value: _paymentMethodLabel(),
                          cardBg: cardBg,
                          borderColor: borderColor,
                          onTap: _editConfirmationPaymentMethod,
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: sp),
                  Material(
                    color: Colors.transparent,
                    child: InkWell(
                      onTap: _editConfirmationPassenger,
                      borderRadius: BorderRadius.circular(12),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: cardBg,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: borderColor),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 34,
                              height: 34,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: isDark
                                    ? AppTheme.darkSurfaceContainer
                                    : AppTheme.grey100,
                              ),
                              child: const Icon(Icons.person_outline, size: 18),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Passager',
                                    style: GoogleFonts.poppins(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  Text(
                                    _passengerSummaryLabel,
                                    style: GoogleFonts.poppins(
                                      fontSize: 12,
                                      color: mutedColor,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Text(
                              'Modifier',
                              style: GoogleFonts.poppins(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: AppTheme.primaryOrange,
                              ),
                            ),
                            Icon(
                              Icons.chevron_right_rounded,
                              size: 20,
                              color: mutedColor,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  SizedBox(height: sp * 1.2),
                  Text(
                    'Annulation gratuite pendant 2 min après confirmation',
                    textAlign: TextAlign.center,
                    style: GoogleFonts.poppins(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: mutedColor,
                    ),
                  ),
                  SizedBox(height: sp * 0.8),
                  SizedBox(
                    height: 54,
                    child: ElevatedButton(
                      onPressed: _canSubmitBooking
                          ? () {
                              HapticFeedbackHelper.medium();
                              _submitBooking();
                            }
                          : null,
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
                    onPressed: () => _goToReservationStep(2),
                    child: const Text('Modifier le trajet'),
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
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final routePoints = _routePolylines.isNotEmpty
        ? _routePolylines.first.points
        : null;
    final customMarkers = <Marker>[
      if (_pickupLocation != null)
        MapUberStyleHelper.clientLocationMarker(
          id: const MarkerId('confirm_pickup'),
          position: _pickupLocation!,
        ),
      if (_destinationLocation != null)
        MapUberStyleHelper.selectionPinMarker(
          id: const MarkerId('confirm_destination'),
          position: _destinationLocation!,
          dark: isDark,
        ),
    ];
    return ModernMapWidget(
      key: ValueKey('reservation_confirmation_map_$_confirmationMapEpoch'),
      pickupLocation: _pickupLocation,
      destinationLocation: _destinationLocation,
      polylines: _routePolylines.isNotEmpty ? _routePolylines.toList() : null,
      routePointsForAnimation: routePoints,
      customMarkers: customMarkers,
      showPickupMarker: false,
      showDestinationMarker: false,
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
    final initial = name.isNotEmpty ? name.substring(0, 1).toUpperCase() : '?';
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
    required Widget marker,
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
          marker,
          const SizedBox(width: 10),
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

  /// Pastille compacte confirmation, responsive et lisible.
  Widget _step4DetailCard({
    required Widget iconWidget,
    required String label,
    required String value,
    required Color cardBg,
    required Color borderColor,
    VoidCallback? onTap,
  }) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final verySmall = ResponsiveHelper.isVerySmallScreen(context);
    final idleFg = isDark ? AppTheme.darkTextSecondary : AppTheme.grey800;
    final labelFg = isDark ? AppTheme.darkTextTertiary : AppTheme.grey500;
    final hPad = verySmall ? 8.0 : 10.0;
    final vPad = verySmall ? 8.0 : 9.0;
    final labelSize = verySmall ? 10.0 : 10.5;
    final valueSize = verySmall ? 12.0 : 12.5;

    final content = LayoutBuilder(
      builder: (context, constraints) {
        final stacked = constraints.maxWidth < 132;
        return AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOutCubic,
          constraints: const BoxConstraints(minHeight: 40),
          padding: EdgeInsets.symmetric(horizontal: hPad, vertical: vPad),
          decoration: BoxDecoration(
            color: cardBg,
            borderRadius: BorderRadius.circular(stacked ? 14 : 999),
            border: Border.all(
              color: borderColor.withValues(alpha: isDark ? 0.9 : 1),
            ),
          ),
          child: stacked
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    iconWidget,
                    const SizedBox(width: 6),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.poppins(
                              fontSize: labelSize,
                              fontWeight: FontWeight.w600,
                              height: 1.1,
                              color: labelFg,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            value,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.poppins(
                              fontSize: valueSize,
                              fontWeight: FontWeight.w700,
                              height: 1.15,
                              color: idleFg,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (onTap != null) ...[
                      const SizedBox(width: 4),
                      Icon(
                        Icons.edit_rounded,
                        size: 13,
                        color: isDark
                            ? AppTheme.darkTextTertiary
                            : AppTheme.grey500,
                      ),
                    ],
                  ],
                )
              : Row(
                  children: [
                    iconWidget,
                    const SizedBox(width: 6),
                    Expanded(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text.rich(
                          TextSpan(
                            children: [
                              TextSpan(
                                text: '$label · ',
                                style: GoogleFonts.poppins(
                                  fontSize: labelSize,
                                  fontWeight: FontWeight.w600,
                                  height: 1.1,
                                  color: labelFg,
                                ),
                              ),
                              TextSpan(
                                text: value,
                                style: GoogleFonts.poppins(
                                  fontSize: valueSize,
                                  fontWeight: FontWeight.w700,
                                  height: 1.1,
                                  color: idleFg,
                                ),
                              ),
                            ],
                          ),
                          maxLines: 1,
                          softWrap: false,
                        ),
                      ),
                    ),
                    if (onTap != null) ...[
                      const SizedBox(width: 4),
                      Icon(
                        Icons.edit_rounded,
                        size: 13,
                        color: isDark
                            ? AppTheme.darkTextTertiary
                            : AppTheme.grey500,
                      ),
                    ],
                  ],
                ),
        );
      },
    );

    if (onTap == null) return content;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: content,
      ),
    );
  }

  Future<void> _pickPassengerFromContacts() async {
    final hasPermission = await FlutterContacts.requestPermission(
      readonly: true,
    );
    if (!hasPermission) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Accès aux contacts refusé. Saisissez le passager à la main.',
            ),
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
              'Ce contact n\'a pas de numéro. Saisissez-le à la main.',
            ),
          ),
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

/// Pin central : drop local (AnimationController), sans setState parent
/// donc sans rebuild GoogleMap — un seul saut, immédiat.
class _CenterMapDropPin extends StatefulWidget {
  const _CenterMapDropPin({
    super.key,
    required this.headColor,
    required this.stemColor,
    required this.tipColor,
  });

  final Color headColor;
  final Color stemColor;
  final Color tipColor;

  @override
  State<_CenterMapDropPin> createState() => _CenterMapDropPinState();
}

class _CenterMapDropPinState extends State<_CenterMapDropPin>
    with SingleTickerProviderStateMixin {
  static const double _restY = -32;
  static const double _liftY = -46;
  static const Duration _dropDuration = Duration(milliseconds: 260);

  late final AnimationController _controller;
  late final Animation<double> _offsetY;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: _dropDuration);
    _offsetY = Tween<double>(
      begin: _liftY,
      end: _restY,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic));
    _controller.value = 1;
  }

  void drop() {
    if (!mounted) return;
    if (_controller.isAnimating && _controller.value < 0.88) return;
    _controller.forward(from: 0);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _offsetY,
      builder: (context, child) =>
          Transform.translate(offset: Offset(0, _offsetY.value), child: child),
      child: MapUberStyleHelper.centerMapPin(
        headColor: widget.headColor,
        stemColor: widget.stemColor,
        tipColor: widget.tipColor,
      ),
    );
  }
}

class _AddressNavObserver extends NavigatorObserver {
  _AddressNavObserver({required this.onDestinationPopped});

  final VoidCallback onDestinationPopped;

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (route.settings.name == _kAddressDestinationRoute) {
      onDestinationPopped();
    }
  }
}
