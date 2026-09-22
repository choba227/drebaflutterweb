import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart' show kIsWeb, debugPrint;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:intl/intl.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../core/models/booking_model.dart';
import '../../../../core/models/driver_model.dart';
import '../../../../core/models/transaction_model.dart' as tx_model;
import '../../../../core/utils/app_navigation_helper.dart';
import '../../../../core/services/session_logout_service.dart';
import '../../../../core/services/location_service.dart';
import '../../../../core/services/firestore_service.dart';
import '../../../../core/services/session_service.dart';
import '../../../../core/services/wallet_service.dart';
import '../../../../core/services/pricing_service.dart';
import '../../../../core/services/driver_settings_service.dart';
import '../../../../core/services/notification_service.dart';
import '../../../../core/services/favorite_driver_notification_service.dart';
import '../../../../core/utils/booking_estimate_helper.dart';
import '../../../../core/utils/driver_booking_earnings_helper.dart';
import '../../../../core/utils/distance_format_helper.dart';
import '../../../../core/utils/haptic_feedback_helper.dart';
import '../../../../core/widgets/driver/driver_period_dropdown.dart';
import '../../../../core/utils/locked_price_helper.dart';
import '../../../../core/utils/ride_label_helper.dart';
import '../../../../core/utils/responsive_helper.dart';
import '../../../../core/utils/firestore_error_helper.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/background_location_disclosure_dialog.dart';
import '../../../../core/widgets/connectivity_banner.dart';
import '../../../../core/widgets/driver_ride_amount_display.dart';
import '../../../../core/widgets/driver/client_reliability_badge.dart';
import '../../../../core/widgets/notification_bell_listener.dart';
import '../../../../core/widgets/notification_inbox_sheet.dart';
import '../../../../core/widgets/campaign_announcement_dialog.dart';
import '../../../../core/utils/notification_inbox_helper.dart';
import '../../../../core/widgets/ride_in_app_toast.dart';
import '../../../../core/widgets/skeleton_loading.dart';
import '../../../../core/services/sound_service.dart';
import '../../../../core/widgets/theme_shortcut_button.dart';
import '../../../../core/widgets/transaction_receipt_widget.dart';
import '../../../../core/utils/booking_route_guard.dart';
import '../training/driver_training_content.dart';
import '../widgets/driver_ride_invoices_section.dart';
import '../widgets/driver_pending_request_map_sheet.dart';
import '../widgets/driver_withdraw_request_dialog.dart';
import '../widgets/driver_post_approval_onboarding.dart';
import '../../../../core/widgets/driver_blocked_overlay.dart';

/// Couleur du petit libellé mode de paiement (Activité / Transactions).
Color driverPaymentMethodColor(String? method) {
  switch ((method ?? '').trim().toLowerCase()) {
    case 'cash':
    case 'especes':
    case 'espèces':
      return const Color(0xFF7C3AED); // Violet
    case 'amana':
      return const Color(0xFF16A34A); // Vert
    case 'nita':
      return const Color(0xFFC2410C); // Orange foncé
    case 'wallet':
    case 'portefeuille':
      return AppTheme.accentGold; // Or
    default:
      return AppTheme.grey600;
  }
}

class DriverDashboardPage extends StatefulWidget {
  const DriverDashboardPage({
    super.key,
    this.initialTabIndex = 0,
    this.initialFinancesSegment = 0,
  });

  final int initialTabIndex;
  final int initialFinancesSegment;

  /// Compatibilité liens `?tab=` (ancien ordre : Accueil, Courses, Activité, Finances).
  static int normalizeTabIndex(int raw) {
    switch (raw) {
      case 0:
        return 0; // Accueil
      case 1:
        return 1; // Courses
      case 2:
        return 3; // Ancien Activité → fin
      case 3:
        return 2; // Ancien Finances
      case 4:
        return 2; // Ancien Finances (mouvements)
      case 5:
        return 0; // Ancien profil
      default:
        return raw.clamp(0, 3);
    }
  }

  static int financesSegmentFromLegacyTab(int rawTab) => rawTab == 4 ? 1 : 0;

  @override
  State<DriverDashboardPage> createState() => _DriverDashboardPageState();
}

class _DriverDashboardPageState extends State<DriverDashboardPage>
    with TickerProviderStateMixin {
  final _firestore = FirestoreService();

  bool _isLoadingSession = true;

  // Edition profil (inline)
  final _firstNameController = TextEditingController();
  final _lastNameController = TextEditingController();
  final _emailController = TextEditingController();
  final _phoneController = TextEditingController();
  final _licenseController = TextEditingController();
  final _plateController = TextEditingController();
  final _vehicleBrandController = TextEditingController();
  final _vehicleColorController = TextEditingController();
  String? _selectedServiceType = 'simple';
  bool _isEditingProfile = false;

  String? _driverId;
  String? _driverPhoneE164;
  String? _driverName;
  String? _serviceType;
  Driver? _driverData;

  bool _isOnline = false;
  StreamSubscription? _locationSub;
  Timer? _webLocationTimer;
  DateTime? _lastLocationPushAt;
  late TabController _tabController;
  LatLng? _currentPosition;

  // Tracking des nouvelles demandes pour vibration
  Set<String> _knownPendingBookingIds = {};

  // Paramètres de réception (chargés au démarrage)
  double _radiusKm = DriverSettingsService.defaultRadiusKm;
  bool _notificationSoundsEnabled =
      DriverSettingsService.defaultNotificationSounds;
  bool _vibrationEnabled = DriverSettingsService.defaultVibration;

  bool _localeInitialized = false;

  /// Historique : liste mise à jour par le stream, sans rebuild inutile (comparaison avant setState).
  List<Booking> _historyBookings = [];
  StreamSubscription<List<Booking>>? _historySubscription;
  bool _historyFirstEmit = false;
  StreamSubscription<List<Booking>>? _activeBookingGuardSub;
  NotificationBellListener? _notificationBellListener;
  int _unreadNotificationCount = 0;
  String? _notificationBellSessionKey;
  String? _trackedActiveBookingId;
  String? _trackedActiveRideStatus;

  /// Incrémenté au retry Flux pour resouscrire au stream (sans rebuild agressif).
  int _fluxRetryKey = 0;
  int _financesSegment = 0;
  /// Filtre carte Revenu net (Accueil) — indépendant de l’Activité.
  DriverEarningsPeriod _earningsPeriod = DriverEarningsPeriod.today;
  /// Filtre onglet Activité — indépendant du Revenu net Accueil.
  DriverEarningsPeriod _activityPeriod = DriverEarningsPeriod.all;
  final Set<String> _collapsedActivityDateKeys = <String>{};
  final Set<String> _collapsedFluxDateKeys = <String>{};
  String? _fluxTypeFilter;
  int _nearbyPendingCount = 0;
  bool _isWithdrawing = false;
  /// Bannière formation Accueil (dismissible, non bloquante).
  bool _trainingBannerDismissed = true;
  /// Au moins un module de formation déjà commencé / terminé.
  bool _trainingHasProgress = false;

  @override
  void initState() {
    super.initState();
    final index = DriverDashboardPage.normalizeTabIndex(widget.initialTabIndex);
    _financesSegment = widget.initialFinancesSegment.clamp(0, 1);
    if (widget.initialTabIndex == 4) {
      _financesSegment = 1;
    }
    _tabController = TabController(length: 4, vsync: this, initialIndex: index);
    _initializeLocale();
    _loadSession();
    _loadDriverSettings();
    _warmPricingConfig();
  }

  /// Charge la config tarifaire (commission par catégorie) en cache.
  Future<void> _warmPricingConfig() async {
    await PricingService.getPricingConfig();
  }

  double _commissionPercentForBooking(Booking booking) {
    return PricingService.commissionPercentForCategory(
      PricingService.categoryFromBookingFields(
        taxiCategory: booking.taxiCategory,
        serviceType: booking.serviceType,
      ),
    );
  }

  double _requiredCommissionForBooking(Booking booking) {
    final ridePrice =
        LockedPriceHelper.contractPrice(booking) ??
        booking.estimatedPrice ??
        0.0;
    if (ridePrice <= 0) return 0.0;
    return PricingService.commissionOnAmountWithPercent(
      ridePrice,
      _commissionPercentForBooking(booking),
    );
  }

  Future<void> _initializeLocale() async {
    try {
      await initializeDateFormatting('fr', null);
      if (mounted) {
        setState(() => _localeInitialized = true);
      }
    } catch (e) {
      // Ignorer les erreurs d'initialisation, utiliser le formatage par défaut
      if (mounted) {
        setState(() => _localeInitialized = true);
      }
    }
  }

  void _onTabTap(int index) {
    if (_tabController.index == index) return;
    HapticFeedbackHelper.selection();
    _tabController.animateTo(index);
  }

  void _openFinancesTab({int segment = 0}) {
    setState(() => _financesSegment = segment.clamp(0, 1));
    _onTabTap(3);
  }

  Future<void> _openAccountSettings() async {
    HapticFeedbackHelper.light();
    await context.push('/driver-profile-edit');
    if (!mounted) return;
    await _loadDriverData();
  }

  Future<void> _requestWithdraw(double maxAmount) async {
    if (_driverId == null || _isWithdrawing || maxAmount < 1000) return;
    setState(() => _isWithdrawing = true);
    try {
      await showDriverWithdrawRequestDialog(
        context: context,
        driverId: _driverId!,
        driverPhoneE164: _driverPhoneE164,
        maxAmount: maxAmount,
      );
    } finally {
      if (mounted) setState(() => _isWithdrawing = false);
    }
  }

  Future<void> _loadDriverSettings() async {
    final radius = await DriverSettingsService.getRadiusKm();
    final sounds = await DriverSettingsService.getNotificationSoundsEnabled();
    final vibration = await DriverSettingsService.getVibrationEnabled();
    if (mounted) {
      setState(() {
        _radiusKm = radius;
        _notificationSoundsEnabled = sounds;
        _vibrationEnabled = vibration;
      });
    }
  }

  @override
  void dispose() {
    _locationSub?.cancel();
    _webLocationTimer?.cancel();
    _historySubscription?.cancel();
    _activeBookingGuardSub?.cancel();
    _notificationBellListener?.dispose();
    _notificationBellListener = null;
    _tabController.dispose();
    _firstNameController.dispose();
    _lastNameController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    _licenseController.dispose();
    _plateController.dispose();
    _vehicleBrandController.dispose();
    _vehicleColorController.dispose();
    super.dispose();
  }

  Future<void> _loadDriverData() async {
    final driverId = _driverId;
    if (driverId == null) {
      return;
    }

    try {
      final driver = await _firestore.getDriver(driverId);
      if (!mounted) return;
      if (driver == null) {
        await _loadProfileFromSession();
        return;
      }
      setState(() {
        _driverData = driver;
        _selectedServiceType = driver.serviceType ?? _selectedServiceType;
        // Synchroniser le type de service pour le filtrage des demandes
        _serviceType = driver.serviceType ?? _serviceType;
        // Synchroniser le statut en ligne depuis Firestore
        _isOnline = driver.isOnline == true;
        if (!_isEditingProfile) {
          _firstNameController.text = driver.firstName;
          _lastNameController.text = driver.lastName;
          _emailController.text = driver.email ?? '';
          _phoneController.text = driver.phone;
          _licenseController.text = driver.license ?? '';
          _plateController.text = driver.plate ?? '';
          _vehicleBrandController.text = driver.vehicleBrand ?? '';
          _vehicleColorController.text = driver.vehicleColor ?? '';
        }
      });
      unawaited(_loadTrainingBannerState(driverId));

      // Si le chauffeur est en ligne mais qu'il n'y a pas de listener actif, le démarrer
      if (_isOnline && _locationSub == null && _driverId != null) {
        try {
          final pos = await LocationService.getCurrentPosition();
          if (pos != null && mounted) {
            setState(
              () => _currentPosition = LatLng(pos.latitude, pos.longitude),
            );
            await _firestore.updateDriverLocation(
              _driverId!,
              pos.latitude,
              pos.longitude,
              heading: pos.heading,
            );
            _lastLocationPushAt = DateTime.now();
            await _locationSub?.cancel();
            final currentDriverId =
                _driverId; // Capturer pour éviter les problèmes de concurrence
            _locationSub = LocationService.getPositionStream().listen(
              (p) async {
                // Vérifier que le mode en ligne est toujours actif et que le driverId n'a pas changé
                if (!_isOnline || currentDriverId != _driverId || !mounted)
                  return;
                if (mounted)
                  setState(
                    () => _currentPosition = LatLng(p.latitude, p.longitude),
                  );
                final now = DateTime.now();
                if (_lastLocationPushAt == null ||
                    now.difference(_lastLocationPushAt!).inSeconds >= 5) {
                  _lastLocationPushAt = now;
                  try {
                    // Vérifier à nouveau avant d'envoyer à Firestore
                    if (_isOnline && currentDriverId == _driverId) {
                      await _firestore.updateDriverLocation(
                        currentDriverId!,
                        p.latitude,
                        p.longitude,
                        heading: p.heading,
                      );
                    }
                  } catch (e) {
                    debugPrint('Erreur mise à jour position: $e');
                  }
                }
              },
              onError: (error) {
                debugPrint('Erreur stream position au chargement: $error');
              },
            );
          }
        } catch (e) {
          debugPrint('Erreur lors de la réactivation du mode en ligne: $e');
          // Si erreur, désactiver le mode en ligne pour éviter un état incohérent
          if (mounted) {
            setState(() => _isOnline = false);
            await _firestore.updateDriverOnlineStatus(_driverId!, false);
          }
        }
      }
    } catch (e) {
      debugPrint('Erreur chargement données chauffeur: $e');
    }
  }

  Future<void> _loadProfileFromSession() async {
    try {
      final name = await SessionService.getDriverName();
      final phone = await SessionService.getDriverPhoneE164();
      final serviceType = await SessionService.getDriverServiceType();
      if (!mounted || _isEditingProfile) return;
      setState(() {
        if (name != null && name.trim().isNotEmpty) {
          final parts = name.trim().split(' ');
          _firstNameController.text = parts.first;
          if (parts.length > 1) {
            _lastNameController.text = parts.sublist(1).join(' ');
          }
        }
        if (phone != null && phone.trim().isNotEmpty) {
          _phoneController.text = phone
              .replaceAll('+227', '')
              .replaceAll(RegExp(r'\D'), '');
        }
        if (serviceType != null && serviceType.trim().isNotEmpty) {
          _selectedServiceType = serviceType.toLowerCase();
        }
      });
    } catch (e) {
      debugPrint('Erreur chargement session profil: $e');
    }
  }

  Future<void> _loadStatistics() async {
    final driverId = _driverId;
    if (driverId == null) return;
    try {
      await _firestore.watchDriverBookings(driverId).first;
    } catch (e) {
      debugPrint('Erreur chargement statistiques: $e');
    }
  }

  Future<void> _loadSession() async {
    final id = await SessionService.getDriverId();
    final phone = await SessionService.getDriverPhoneE164();
    final name = await SessionService.getDriverName();
    final serviceType = await SessionService.getDriverServiceType();
    if (id != null && id.isNotEmpty) {
      await WalletService.ensureDriverWallet(id);
    }
    if (!mounted) return;
    setState(() {
      _driverId = id;
      _driverPhoneE164 = phone;
      _driverName = name;
      _serviceType = serviceType;
      _isLoadingSession = false;
    });
    if (id != null && id.isNotEmpty) {
      await NotificationService.saveTokenToDriver(id);
      await NotificationService.requestNotificationPermission();
      _loadDriverData();
      _loadStatistics();
      _startHistorySubscription();
      _bindActiveBookingGuard();
      _bindNotificationBell();
    }
  }

  void _bindNotificationBell() {
    final driverId = _driverId;
    if (driverId == null || driverId.isEmpty) {
      _notificationBellListener?.dispose();
      _notificationBellListener = null;
      _notificationBellSessionKey = null;
      if (_unreadNotificationCount != 0 && mounted) {
        setState(() => _unreadNotificationCount = 0);
      }
      return;
    }

    final sessionKey = '$driverId|${_driverPhoneE164 ?? ''}';
    if (_notificationBellSessionKey == sessionKey &&
        _notificationBellListener != null) {
      return;
    }
    _notificationBellSessionKey = sessionKey;

    _notificationBellListener?.dispose();
    _notificationBellListener = NotificationBellListener(
      stream: _firestore.watchDriverNotificationsForSession(
        driverId: driverId,
        driverPhoneE164: _driverPhoneE164,
      ),
      soundsEnabled: () => _notificationSoundsEnabled,
      onUnreadCountChanged: (count) {
        if (!mounted || count == _unreadNotificationCount) return;
        setState(() => _unreadNotificationCount = count);
      },
      onNewNotification: ({
        required title,
        required body,
        type,
        bookingId,
        screen,
        item,
      }) {
        if (!mounted) return;
        final payload = item ?? <String, dynamic>{
          'title': title,
          'message': body,
          'type': type,
          'bookingId': bookingId,
          'screen': screen,
        };
        if (NotificationInboxHelper.wantsModal(payload)) {
          unawaited(
            CampaignAnnouncementDialog.showIfNeeded(
              context: context,
              item: payload,
              role: 'driver',
            ),
          );
          return;
        }
        final isNewBooking = (type ?? '').trim().toLowerCase() == 'new_booking';
        RideInAppToast.showNotification(
          context,
          title: title,
          body: body,
          onOpen: () {
            if (isNewBooking) {
              _onTabTap(1); // Onglet Courses (demandes)
            } else {
              _showNotifications(context);
            }
          },
        );
      },
    )..start();
  }

  /// Son + vibration + toast quand une nouvelle demande apparaît dans le flux.
  void _alertOnNewPendingBookings(List<Booking> items) {
    if (!_isOnline) {
      _knownPendingBookingIds.removeWhere(
        (id) => !items.any((b) => b.bookingId == id),
      );
      return;
    }
    final newBookings = items
        .where(
          (b) =>
              b.bookingId != null &&
              !_knownPendingBookingIds.contains(b.bookingId),
        )
        .toList();
    // Marquer tout de suite pour éviter double alerte (Accueil + onglet Courses).
    if (newBookings.isNotEmpty) {
      _knownPendingBookingIds.addAll(
        newBookings.map((b) => b.bookingId!).toList(),
      );
    }
    _knownPendingBookingIds.removeWhere(
      (id) => !items.any((b) => b.bookingId == id),
    );
    if (newBookings.isEmpty) return;

    final first = newBookings.first;
    final pickup = first.pickupAddress.trim();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_isOnline) return;
      if (_vibrationEnabled) {
        HapticFeedbackHelper.medium();
      }
      if (_notificationSoundsEnabled) {
        unawaited(SoundService().playNotificationBackground());
      }
      RideInAppToast.showNotification(
        context,
        title: 'Nouvelle demande',
        body: pickup.isNotEmpty
            ? pickup
            : 'Une course est disponible près de vous.',
        onOpen: () => _onTabTap(1),
      );
    });
  }

  void _bindActiveBookingGuard() {
    final driverId = _driverId;
    if (driverId == null || driverId.isEmpty) return;
    _activeBookingGuardSub?.cancel();
    _activeBookingGuardSub = _firestore.watchDriverBookings(driverId).listen((
      bookings,
    ) {
      _handleActiveBookingNavigation(bookings);
    });
  }

  bool _isOnDriverRideFlowRoute() {
    final path = GoRouter.of(context).routerDelegate.state.uri.path;
    return path.contains('/driver-active-ride');
  }

  void _handleActiveBookingNavigation(List<Booking> bookings) {
    if (!mounted) return;

    final active = bookings
        .where(
          (b) =>
              b.bookingId != null &&
              (b.status == 'accepted' || b.status == 'in_progress'),
        )
        .toList();

    if (active.isEmpty) {
      _trackedActiveBookingId = null;
      _trackedActiveRideStatus = null;
      return;
    }

    final booking =
        BookingRouteGuard.pickMostRecentActive(active) ?? active.first;
    final id = booking.bookingId!;
    final rideStatus = booking.rideStatus ?? '';
    if (_isOnDriverRideFlowRoute()) {
      _trackedActiveBookingId = id;
      _trackedActiveRideStatus = rideStatus;
      return;
    }

    if (_trackedActiveBookingId == id &&
        _trackedActiveRideStatus == rideStatus) {
      return;
    }
    _trackedActiveBookingId = id;
    _trackedActiveRideStatus = rideStatus;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (_isOnDriverRideFlowRoute()) return;
      context.go('/driver-active-ride/$id');
    });
  }

  /// Écoute les réservations du chauffeur et met à jour l'historique seulement si la liste a changé (évite flash/rebuild).
  void _startHistorySubscription() {
    final driverId = _driverId;
    if (driverId == null) return;
    _historySubscription?.cancel();
    _historySubscription = _firestore
        .watchDriverBookings(driverId)
        .listen(
          (list) {
            final filtered =
                list
                    .where(
                      (b) => b.status == 'completed' || b.status == 'cancelled',
                    )
                    .toList()
                  ..sort((a, b) {
                    final aDate = a.updatedAt ?? a.createdAt ?? DateTime(1970);
                    final bDate = b.updatedAt ?? b.createdAt ?? DateTime(1970);
                    return bDate.compareTo(aDate);
                  });
            final hasChanged = !_historyListEquals(filtered, _historyBookings);
            if (!mounted) return;
            if (hasChanged || !_historyFirstEmit) {
              setState(() {
                if (hasChanged) {
                  _historyBookings = filtered;
                }
                _historyFirstEmit = true;
              });
            }
          },
          onError: (error, _) {
            debugPrint('Erreur stream historique chauffeur: $error');
            if (!mounted || _historyFirstEmit) return;
            setState(() => _historyFirstEmit = true);
          },
        );
  }

  static bool _historyListEquals(List<Booking> a, List<Booking> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i].bookingId != b[i].bookingId) return false;
      final aDate = a[i].updatedAt ?? a[i].createdAt;
      final bDate = b[i].updatedAt ?? b[i].createdAt;
      if (aDate != bDate) return false;
    }
    return true;
  }

  Future<void> _logout() async {
    final shouldLogout = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Déconnexion'),
        content: const Text('Voulez-vous vraiment vous déconnecter ?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Annuler'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Déconnexion'),
          ),
        ],
      ),
    );
    if (shouldLogout == true) {
      await SessionLogoutService.logout();
      if (!mounted) return;
      AppNavigationHelper.logout(context);
    }
  }

  static double get _kMinCreditToOperate =>
      WalletService.minBalanceToOperateFCFA;
  static const double _kDebtLimitFCFA = WalletService.debtLimitFCFA;

  void _syncNearbyPendingCount(int count) {
    if (_nearbyPendingCount == count) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() => _nearbyPendingCount = count);
    });
  }

  void _showInsufficientCommissionDialog({
    required double operationalFunds,
    required double requiredCommission,
    double balance = 0,
    double withdrawable = 0,
  }) {
    final shortfall = requiredCommission > operationalFunds
        ? (requiredCommission - operationalFunds)
        : 0.0;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Icon(Icons.account_balance_wallet, color: AppTheme.primaryOrange),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                'Fonds insuffisants pour accepter',
                style: GoogleFonts.poppins(fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
        content: Text(
          'La commission est prélevée à l\'acceptation uniquement depuis le solde opérationnel.\n'
          'L\'Argent retirables (Portefeuille) n\'est pas inclus dans ce calcul.\n\n'
          'Commission requise : ${requiredCommission.toStringAsFixed(0)} FCFA\n'
          'Solde opérationnel : ${balance.toStringAsFixed(0)} FCFA\n'
          'Argent retirables (hors calcul opérationnel) : ${withdrawable.toStringAsFixed(0)} FCFA\n'
          'Fonds opérationnels disponibles : ${operationalFunds.toStringAsFixed(0)} FCFA\n'
          'Recharge conseillée : ${shortfall.toStringAsFixed(0)} FCFA',
          style: GoogleFonts.poppins(fontSize: 15),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Annuler'),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(ctx);
              context.push(
                '/driver-recharge?reason=commission'
                '&shortfall=${shortfall.round()}'
                '&required=${requiredCommission.round()}',
              );
            },
            child: const Text('Recharger'),
          ),
        ],
      ),
    );
  }

  Future<bool> _confirmWithdrawableUsageForCommission({
    required double requiredCommission,
    required CommissionDeductionResult deduction,
  }) async {
    final shouldProceed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Icon(Icons.info_outline_rounded, color: AppTheme.accentGold),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Confirmer l\'utilisation des gains',
                style: GoogleFonts.poppins(fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
        content: Text(
          'Pour accepter cette course, ${deduction.fromWithdrawable.toStringAsFixed(0)} FCFA seront prélevés depuis votre Argent retirables (Portefeuille).\n\n'
          'Commission totale : ${requiredCommission.toStringAsFixed(0)} FCFA\n'
          'Prélevé sur solde opérationnel : ${deduction.fromBalance.toStringAsFixed(0)} FCFA\n'
          'Prélevé sur Argent retirables : ${deduction.fromWithdrawable.toStringAsFixed(0)} FCFA',
          style: GoogleFonts.poppins(fontSize: 14.5),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Annuler'),
          ),
          OutlinedButton(
            onPressed: () {
              Navigator.pop(ctx, false);
              context.push(
                '/driver-recharge?reason=commission'
                '&required=${requiredCommission.round()}',
              );
            },
            child: const Text('Recharger'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Continuer'),
          ),
        ],
      ),
    );
    return shouldProceed == true;
  }

  Future<void> _startOnline() async {
    if (_isOnline) return;
    final driverId = _driverId;
    if (driverId == null) return;
    HapticFeedbackHelper.medium();
    try {
      final balance = await WalletService.getDriverBalance(driverId);
      if (balance < -_kDebtLimitFCFA && mounted) {
        _showDebtBlockDialog();
        return;
      }
      if (balance < _kMinCreditToOperate && mounted) {
        _showLowCreditDialog();
        return;
      }
      // Communiqué (disclosure) exigé par Google Play avant localisation en arrière-plan
      final backgroundLocationGranted =
          await requestBackgroundLocationWithDisclosure(context);
      if (!backgroundLocationGranted) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'La localisation en arrière-plan est requise pour passer en mode en ligne.',
              ),
              backgroundColor: AppTheme.primaryOrange,
            ),
          );
        }
        return;
      }
      if (!mounted) return;
      final pos = await LocationService.getCurrentPosition();
      if (pos == null) {
        if (mounted) {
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

      // Mettre à jour le statut en ligne AVANT de mettre à jour la position
      await _firestore.updateDriverOnlineStatus(driverId, true);

      final driverName = await SessionService.getDriverName();
      unawaited(
        FavoriteDriverNotificationService.notifyClientsDriverWentOnline(
          driverId: driverId,
          driverName: (driverName != null && driverName.trim().isNotEmpty)
              ? driverName.trim()
              : 'Votre chauffeur',
        ),
      );

      if (mounted) {
        setState(() {
          _currentPosition = LatLng(pos.latitude, pos.longitude);
          _isOnline = true;
        });
      }

      // Mettre à jour la position initiale
      await _firestore.updateDriverLocation(
        driverId,
        pos.latitude,
        pos.longitude,
        heading: pos.heading,
      );
      _lastLocationPushAt = DateTime.now();

      // Démarrer le listener de position
      await _locationSub?.cancel();
      _webLocationTimer?.cancel();
      if (kIsWeb) {
        _webLocationTimer = Timer.periodic(const Duration(seconds: 15), (
          _,
        ) async {
          if (!_isOnline || driverId != _driverId || !mounted) return;
          try {
            final p = await LocationService.getCurrentPosition();
            if (p == null || !mounted) return;
            setState(() => _currentPosition = LatLng(p.latitude, p.longitude));
            await _firestore.updateDriverLocation(
              driverId,
              p.latitude,
              p.longitude,
              heading: p.heading,
            );
            _lastLocationPushAt = DateTime.now();
          } catch (e) {
            debugPrint('Web location update: $e');
          }
        });
      } else {
        _locationSub = LocationService.getPositionStream().listen(
          (p) async {
            // Vérifier que le mode en ligne est toujours actif et que le driverId n'a pas changé
            if (!_isOnline || driverId != _driverId || !mounted) {
              return;
            }

            // Mettre à jour la position locale immédiatement pour l'affichage
            if (mounted) {
              setState(
                () => _currentPosition = LatLng(p.latitude, p.longitude),
              );
            }

            final now = DateTime.now();
            // Mettre à jour la position toutes les 5 secondes pour une meilleure synchronisation
            if (_lastLocationPushAt == null ||
                now.difference(_lastLocationPushAt!).inSeconds >= 5) {
              _lastLocationPushAt = now;
              try {
                // Vérifier à nouveau avant d'envoyer à Firestore
                if (_isOnline && driverId == _driverId) {
                  await _firestore.updateDriverLocation(
                    driverId,
                    p.latitude,
                    p.longitude,
                    heading: p.heading,
                  );
                }
              } catch (e) {
                debugPrint('Erreur mise à jour position: $e');
                // Ne pas arrêter le listener en cas d'erreur, continuer à essayer
              }
            }
          },
          onError: (error) {
            debugPrint('Erreur stream position: $error');
            // En cas d'erreur du stream, ne pas désactiver le mode en ligne automatiquement
            // L'utilisateur peut toujours le faire manuellement
          },
        );
      }
    } catch (e) {
      debugPrint('Erreur mode en ligne: $e');
      if (mounted) {
        setState(() => _isOnline = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Erreur lors de l\'activation: ${e.toString()}'),
            backgroundColor: AppTheme.errorRed,
          ),
        );
      }
    }
  }

  void _showLowCreditDialog() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: AppTheme.accentGold),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                'Crédit insuffisant',
                style: GoogleFonts.poppins(fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
        content: Text(
          'Votre solde doit être d\'au moins ${_kMinCreditToOperate.toStringAsFixed(0)} FCFA pour recevoir des demandes de course et utiliser la carte.\n\nRechargez votre compte dans Portefeuille.',
          style: GoogleFonts.poppins(fontSize: 15),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('OK'),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(ctx);
              context.push('/driver-recharge');
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.primary,
              foregroundColor: Theme.of(ctx).colorScheme.onPrimary,
            ),
            child: const Text('Recharger'),
          ),
        ],
      ),
    );
  }

  void _showDebtBlockDialog() {
    final ctx = context;
    showDialog(
      context: ctx,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Icon(Icons.block, color: AppTheme.errorRed),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                'Services suspendus',
                style: GoogleFonts.poppins(fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
        content: Text(
          'Les services Dréba vous sont refusés jusqu\'au paiement de votre solde (à partir de -${_kDebtLimitFCFA.toStringAsFixed(0)} FCFA).\n\nRechargez votre compte dans Portefeuille pour débloquer l\'accès.',
          style: GoogleFonts.poppins(fontSize: 15),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('OK'),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(ctx);
              context.push('/driver-recharge');
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.errorRed,
              foregroundColor: Theme.of(ctx).colorScheme.onError,
            ),
            child: const Text('Recharger'),
          ),
        ],
      ),
    );
  }

  Future<void> _stopOnline() async {
    if (!_isOnline) return;
    HapticFeedbackHelper.light();

    // Annuler le listener de position d'abord
    await _locationSub?.cancel();
    _webLocationTimer?.cancel();
    _locationSub = null;

    // Mettre à jour Firestore avant de mettre à jour l'état local
    if (_driverId != null) {
      try {
        await _firestore.updateDriverOnlineStatus(_driverId!, false);
      } catch (e) {
        debugPrint('Erreur lors de la désactivation du mode en ligne: $e');
        // Continuer même en cas d'erreur pour permettre à l'utilisateur de se déconnecter
      }
    }

    // Mettre à jour l'état local après avoir mis à jour Firestore
    if (mounted) {
      setState(() {
        _isOnline = false;
        _currentPosition = null; // Réinitialiser la position
      });
    }
  }

  Future<void> _accept(Booking b) async {
    if (b.bookingId == null || _driverId == null || _isAccepting) return;
    HapticFeedbackHelper.medium();

    final requiredCommission = _requiredCommissionForBooking(b);
    if (requiredCommission > 0) {
      final funds = await WalletService.getDriverWalletFunds(_driverId!);
      if (funds.operationalTotal < requiredCommission) {
        if (mounted) {
          _showInsufficientCommissionDialog(
            operationalFunds: funds.operationalTotal,
            requiredCommission: requiredCommission,
            balance: funds.balance,
            withdrawable: funds.withdrawableEarnings,
          );
        }
        return;
      }
      final deduction = WalletService.planCommissionDeduction(
        balance: funds.balance,
        withdrawableEarnings: funds.withdrawableEarnings,
        commission: requiredCommission,
      );
      if (deduction.fromWithdrawable > 0) {
        final consented = await _confirmWithdrawableUsageForCommission(
          requiredCommission: requiredCommission,
          deduction: deduction,
        );
        if (!consented) return;
      }
    }

    setState(() => _isAccepting = true);
    try {
      await _firestore.acceptBooking(
        bookingId: b.bookingId!,
        driverId: _driverId!,
        driverName: _driverName ?? 'Chauffeur',
        driverPhoneE164: _driverPhoneE164 ?? '',
      );
      if (_notificationSoundsEnabled) {
        unawaited(SoundService().playNotificationBackground());
      }
      _loadStatistics();
      if (mounted) {
        context.go('/driver-active-ride/${b.bookingId}');
      }
    } catch (e, st) {
      debugPrint('acceptBooking error: $e\n$st');
      final errorText = FirestoreErrorHelper.userFriendlyMessage(e);
      final lowerError = errorText.toLowerCase();
      final insufficientCommissionError =
          lowerError.contains('solde crédit insuffisant') ||
          lowerError.contains('solde credit insuffisant');

      if (mounted) {
        if (insufficientCommissionError) {
          final funds = await WalletService.getDriverWalletFunds(_driverId!);
          _showInsufficientCommissionDialog(
            operationalFunds: funds.operationalTotal,
            requiredCommission: requiredCommission,
            balance: funds.balance,
            withdrawable: funds.withdrawableEarnings,
          );
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Erreur: $errorText'),
              backgroundColor: AppTheme.errorRed,
            ),
          );
        }
      }
    } finally {
      if (mounted) setState(() => _isAccepting = false);
    }
  }

  Future<void> _showPendingRequestPreview(Booking b) async {
    await showDriverPendingRequestMapSheet(
      context,
      booking: b,
      commissionPercent: _commissionPercentForBooking(b),
      requiredCommission: _requiredCommissionForBooking(b),
      isProcessing: _isAccepting,
      onAccept: () => _accept(b),
      onReject: () => _reject(b),
    );
  }

  Future<void> _reject(Booking b) async {
    if (b.bookingId == null || _driverId == null) return;
    HapticFeedbackHelper.selection();
    await _firestore.rejectBooking(
      bookingId: b.bookingId!,
      driverId: _driverId!,
    );
    if (_notificationSoundsEnabled) {
      unawaited(SoundService().playNotificationBackground());
    }
    _loadStatistics();
  }

  bool _isAccepting = false;

  double? _distanceToPickup(Booking b) {
    if (_currentPosition == null) return null;
    final pickup = b.pickupLocation;
    if (pickup.isEmpty) return null;
    final lat = pickup['lat'] ?? pickup['latitude'];
    final lng = pickup['lng'] ?? pickup['longitude'] ?? pickup['lon'];
    if (lat == null || lng == null) return null;
    return LocationService.calculateDistance(
      _currentPosition!.latitude,
      _currentPosition!.longitude,
      (lat is num) ? lat.toDouble() : 0,
      (lng is num) ? lng.toDouble() : 0,
    );
  }

  String _serviceTypeLabel(String? s) {
    if (s == null || s.isEmpty) return '';
    switch (s.toLowerCase()) {
      case 'simple':
        return 'Simple';
      case 'standard':
        return 'Standard';
      case 'vip':
        return 'VIP';
      default:
        return s;
    }
  }

  String _paymentLabel(String? p) {
    if (p == null || p.isEmpty) return '—';
    switch (p.toLowerCase()) {
      case 'cash':
        return 'Espèces';
      case 'wallet':
        return 'Wallet';
      case 'nita':
        return 'NITA';
      case 'amana':
        return 'AMANA';
      default:
        return p;
    }
  }

  @override
  Widget build(BuildContext context) {
    final scaffoldBg = Theme.of(context).scaffoldBackgroundColor;
    return Scaffold(
      backgroundColor: scaffoldBg,
      body: Stack(
        children: [
          SafeArea(
            child: Column(
              children: [
                const ConnectivityBanner(),
                _buildHeader(),
                Expanded(
                  child: _isLoadingSession
                      ? const SkeletonPageLoading(message: 'Chargement...')
                      : _driverId == null
                      ? const Center(child: Text('Session introuvable'))
                      : TabBarView(
                          controller: _tabController,
                          physics: const NeverScrollableScrollPhysics(),
                          children: [
                            _KeepAliveTab(child: _buildHomeTab()),
                            _KeepAliveTab(child: _buildRidesTab()),
                            _KeepAliveTab(child: _buildHistoryTab()),
                            _KeepAliveTab(child: _buildFinancesTab()),
                          ],
                        ),
                ),
              ],
            ),
          ),
          if (_driverData?.isBlocked == true)
            Positioned.fill(
              child: DriverBlockedOverlay(
                blockMessage: _driverData?.blockMessage,
                blockReason: _driverData?.blockReason,
                driverId: _driverId,
                driverName: _driverName ?? 'Chauffeur',
              ),
            )
          else if (_driverData?.status == 'approved' &&
              _driverData?.postApprovalOnboardingCompleted != true &&
              _driverId != null)
            Positioned.fill(
              child: DriverPostApprovalOnboarding(
                driverId: _driverId!,
                driverName: _driverName ?? _driverData?.fullName ?? 'Chauffeur',
                onCompleted: () => _loadDriverData(),
              ),
            ),
        ],
      ),
      bottomNavigationBar: _driverId != null
          ? _buildBottomNavigationBar(context)
          : null,
    );
  }

  Widget _buildHeader() {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final headerBg = theme.colorScheme.surface;
    final headerFg = theme.colorScheme.onSurface;
    final titleColor = theme.colorScheme.onSurface;
    final photoUrl = _driverData?.profilePhotoUrl?.trim();
    final hasPhoto = photoUrl != null && photoUrl.isNotEmpty;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: headerBg,
        boxShadow: isDark
            ? null
            : [
                BoxShadow(
                  color: theme.colorScheme.shadow.withOpacity(0.08),
                  blurRadius: 4,
                ),
              ],
        border: isDark
            ? Border(bottom: BorderSide(color: AppTheme.darkBorder, width: 1))
            : null,
      ),
      child: Row(
        children: [
          IconButton(
            icon: Icon(Icons.menu, color: headerFg),
            onPressed: () => _showMenu(context),
          ),
          Expanded(
            child: Text(
              _driverName ?? 'Taxi DREBA',
              style: GoogleFonts.poppins(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: titleColor,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const ThemeShortcutButton(),
          IconButton(
            icon: _unreadNotificationCount > 0
                ? Badge(
                    label: Text(
                      _unreadNotificationCount > 9
                          ? '9+'
                          : '$_unreadNotificationCount',
                      style: const TextStyle(fontSize: 10),
                    ),
                    child: Icon(
                      Icons.notifications_outlined,
                      color: headerFg,
                    ),
                  )
                : Icon(Icons.notifications_outlined, color: headerFg),
            onPressed: () => _showNotifications(context),
          ),
          IconButton(
            tooltip: 'Mon profil',
            onPressed: _openAccountSettings,
            icon: CircleAvatar(
              radius: 18,
              backgroundColor: AppTheme.accentGold.withOpacity(0.25),
              backgroundImage:
                  hasPhoto ? CachedNetworkImageProvider(photoUrl) : null,
              child: hasPhoto
                  ? null
                  : Icon(Icons.person, color: headerFg, size: 22),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBottomNavigationBar(BuildContext context) {
    return AnimatedBuilder(
      animation: _tabController,
      builder: (context, _) {
        final colorScheme = Theme.of(context).colorScheme;
        final isDark = Theme.of(context).brightness == Brightness.dark;
        final coursesIcon = _nearbyPendingCount > 0
            ? Badge(
                label: Text(
                  _nearbyPendingCount > 9 ? '9+' : '$_nearbyPendingCount',
                  style: const TextStyle(fontSize: 10),
                ),
                child: const Icon(Icons.directions_car_outlined),
              )
            : const Icon(Icons.directions_car_outlined);
        final coursesActiveIcon = _nearbyPendingCount > 0
            ? Badge(
                label: Text(
                  _nearbyPendingCount > 9 ? '9+' : '$_nearbyPendingCount',
                  style: const TextStyle(fontSize: 10),
                ),
                child: const Icon(Icons.directions_car_filled_rounded),
              )
            : const Icon(Icons.directions_car_filled_rounded);

        return Container(
          decoration: BoxDecoration(
            color: colorScheme.surface,
            border: Border(
              top: BorderSide(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.08)
                    : Colors.black.withValues(alpha: 0.06),
                width: 0.5,
              ),
            ),
          ),
          child: BottomNavigationBar(
            currentIndex: _tabController.index,
            onTap: _onTabTap,
            type: BottomNavigationBarType.fixed,
            backgroundColor: Colors.transparent,
            elevation: 0,
            selectedItemColor: colorScheme.primary,
            unselectedItemColor:
                colorScheme.onSurfaceVariant.withValues(alpha: 0.85),
            selectedFontSize: 11,
            unselectedFontSize: 11,
            selectedLabelStyle: GoogleFonts.poppins(
              fontWeight: FontWeight.w600,
              height: 1.2,
            ),
            unselectedLabelStyle: GoogleFonts.poppins(
              fontWeight: FontWeight.w500,
              height: 1.2,
            ),
            items: [
              const BottomNavigationBarItem(
                icon: Icon(Icons.home_outlined),
                activeIcon: Icon(Icons.home_rounded),
                label: 'Accueil',
              ),
              BottomNavigationBarItem(
                icon: coursesIcon,
                activeIcon: coursesActiveIcon,
                label: 'Courses',
              ),
              const BottomNavigationBarItem(
                icon: Icon(Icons.receipt_outlined),
                activeIcon: Icon(Icons.receipt_rounded),
                label: 'Activité',
              ),
              const BottomNavigationBarItem(
                icon: Icon(Icons.account_balance_wallet_outlined),
                activeIcon: Icon(Icons.account_balance_wallet_rounded),
                label: 'Finances',
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildNetRevenueCard() {
    if (_driverId == null) return const SizedBox.shrink();
    final numberFormat = NumberFormat('#,###', 'fr');
    return StreamBuilder<List<Booking>>(
      stream: _firestore.watchDriverBookings(_driverId!),
      builder: (context, snapshot) {
        final bookings = snapshot.data ?? [];
        final netRevenue = DriverBookingEarningsHelper.sumNetEarningsForPeriod(
          bookings,
          _earningsPeriod,
        );
        final periodLabel = DriverBookingEarningsHelper.periodLabel(
          _earningsPeriod,
        );
        return Container(
          padding: ResponsiveHelper.cardPadding(context),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [AppTheme.accentGold, AppTheme.primaryYellow],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(20),
            boxShadow: [
              BoxShadow(
                color: AppTheme.accentGold.withOpacity(0.35),
                blurRadius: 16,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Revenu net · $periodLabel',
                          style: GoogleFonts.poppins(
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                            color: Colors.white.withOpacity(0.9),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${numberFormat.format(netRevenue.round())} FCFA',
                          style: GoogleFonts.poppins(
                            fontSize: 22,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Après commission Dréba',
                          style: GoogleFonts.poppins(
                            fontSize: 11,
                            color: Colors.white.withOpacity(0.85),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    Icons.account_balance_wallet,
                    size: 48,
                    color: Colors.white.withOpacity(0.9),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Align(
                alignment: Alignment.centerLeft,
                child: DriverPeriodDropdown(
                  value: _earningsPeriod,
                  lightOnGold: true,
                  onChanged: (period) {
                    setState(() => _earningsPeriod = period);
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _loadTrainingBannerState(String driverId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final dismissed =
          prefs.getBool('training_banner_dismissed_$driverId') == true;
      final trainingDone =
          (_driverData?.trainingVersion ?? 0) >= kDriverTrainingVersion;
      final progressKey = 'driver_training_v${kDriverTrainingVersion}_$driverId';
      final completed = prefs.getStringList(progressKey) ?? const <String>[];
      if (!mounted) return;
      setState(() {
        _trainingBannerDismissed = dismissed || trainingDone;
        _trainingHasProgress = completed.isNotEmpty;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _trainingBannerDismissed = false;
          _trainingHasProgress = false;
        });
      }
    }
  }

  Future<void> _dismissTrainingBanner() async {
    final driverId = _driverId;
    setState(() => _trainingBannerDismissed = true);
    if (driverId == null) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('training_banner_dismissed_$driverId', true);
    } catch (_) {}
  }

  Future<void> _openDriverTraining() async {
    HapticFeedbackHelper.selection();
    await context.push('/driver-training');
    if (!mounted) return;
    await _loadDriverData();
  }

  bool get _showTrainingBanner {
    if (_trainingBannerDismissed) return false;
    if (_driverData?.status != 'approved') return false;
    if (_driverData?.postApprovalOnboardingCompleted != true) return false;
    return (_driverData?.trainingVersion ?? 0) < kDriverTrainingVersion;
  }

  Widget _buildTrainingHomeBanner() {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final ctaLabel = _trainingHasProgress ? 'Continuer' : 'Commencer';
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 14, 8, 14),
      decoration: BoxDecoration(
        color: isDark ? AppTheme.darkCard : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark ? AppTheme.darkBorder : AppTheme.grey200,
        ),
        boxShadow: isDark
            ? null
            : [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.06),
                  blurRadius: 16,
                  offset: const Offset(0, 4),
                ),
              ],
      ),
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
              Icons.school_rounded,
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
                  'Formation chauffeur',
                  style: GoogleFonts.poppins(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: theme.colorScheme.onSurface,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  'Modules courts pour bien démarrer',
                  style: GoogleFonts.poppins(
                    fontSize: 12,
                    color: isDark
                        ? AppTheme.darkTextSecondary
                        : AppTheme.grey600,
                  ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  height: 40,
                  child: ElevatedButton(
                    onPressed: _openDriverTraining,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.primaryBlack,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(horizontal: 18),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(24),
                      ),
                    ),
                    child: Text(
                      ctaLabel,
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
            tooltip: 'Masquer',
            onPressed: _dismissTrainingBanner,
            visualDensity: VisualDensity.compact,
            style: IconButton.styleFrom(
              foregroundColor:
                  isDark ? AppTheme.darkTextTertiary : AppTheme.grey500,
              padding: const EdgeInsets.all(6),
              minimumSize: const Size(36, 36),
            ),
            icon: const Icon(Icons.close_rounded, size: 20),
          ),
        ],
      ),
    );
  }

  Widget _buildDriverBalanceActionBanner({
    required IconData icon,
    required String title,
    required String message,
    required bool urgent,
  }) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isDark ? AppTheme.darkCard : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: urgent
              ? AppTheme.errorRed.withValues(alpha: 0.45)
              : (isDark ? AppTheme.darkBorder : AppTheme.grey200),
        ),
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
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: urgent ? AppTheme.errorRed : AppTheme.primaryBlack,
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, color: Colors.white, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: GoogleFonts.poppins(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: urgent
                            ? AppTheme.errorRed
                            : theme.colorScheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      message,
                      style: GoogleFonts.poppins(
                        fontSize: 12,
                        height: 1.35,
                        color: isDark
                            ? AppTheme.darkTextSecondary
                            : AppTheme.grey700,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 40,
            child: ElevatedButton(
              onPressed: () {
                HapticFeedbackHelper.selection();
                context.push('/driver-recharge');
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.primaryBlack,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(24),
                ),
              ),
              child: Text(
                'Recharger',
                style: GoogleFonts.poppins(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHomeTab() {
    return ListView(
      padding: ResponsiveHelper.containerPadding(context),
      children: [
        if (_showTrainingBanner) ...[
          _buildTrainingHomeBanner(),
          const SizedBox(height: 16),
        ],
        _buildNetRevenueCard(),
        const SizedBox(height: 16),
        StreamBuilder<double>(
          key: ValueKey('driver_balance_online_$_driverId'),
          stream: _driverId != null
              ? WalletService.watchDriverBalance(_driverId!)
              : Stream.value(0.0),
          builder: (context, snapshot) {
            final balance = snapshot.data ?? 0.0;
            final debtBlocked = balance < -_kDebtLimitFCFA;
            final canGoOnline = balance >= _kMinCreditToOperate && !debtBlocked;
            if (debtBlocked && _isOnline) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted && _isOnline) _stopOnline();
              });
            }
            final colorScheme = Theme.of(context).colorScheme;
            final isDark = colorScheme.brightness == Brightness.dark;
            return Container(
              decoration: BoxDecoration(
                color: isDark ? AppTheme.darkCard : colorScheme.surface,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: _isOnline && canGoOnline
                      ? AppTheme.primaryGreen.withOpacity(isDark ? 0.5 : 0.3)
                      : (isDark ? AppTheme.darkBorder : AppTheme.grey300),
                  width: _isOnline && canGoOnline ? 2 : 1,
                ),
                boxShadow: isDark
                    ? null
                    : [
                        BoxShadow(
                          color: _isOnline && canGoOnline
                              ? AppTheme.primaryGreen.withOpacity(0.15)
                              : Theme.of(
                                  context,
                                ).colorScheme.shadow.withOpacity(0.05),
                          blurRadius: 12,
                          offset: const Offset(0, 4),
                        ),
                      ],
              ),
              child: SwitchListTile(
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 8,
                ),
                title: Row(
                  children: [
                    Icon(
                      _isOnline && canGoOnline
                          ? Icons.check_circle
                          : Icons.radio_button_unchecked,
                      color: _isOnline && canGoOnline
                          ? AppTheme.primaryGreen
                          : AppTheme.grey500,
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      _isOnline && canGoOnline
                          ? 'Disponible'
                          : 'Indisponible',
                      style: GoogleFonts.poppins(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: Theme.of(context).colorScheme.onSurface,
                      ),
                    ),
                  ],
                ),
                subtitle: Padding(
                  padding: const EdgeInsets.only(left: 28, top: 4),
                  child: Text(
                    canGoOnline
                        ? (_isOnline
                              ? 'Prêt à recevoir des courses'
                              : 'Hors ligne')
                        : debtBlocked
                        ? 'Services refusés : payez votre solde (${balance.toStringAsFixed(0)} FCFA)'
                        : 'Rechargez au moins ${_kMinCreditToOperate.toStringAsFixed(0)} FCFA',
                    style: GoogleFonts.poppins(
                      color: canGoOnline
                          ? (_isOnline
                                ? AppTheme.primaryGreen
                                : AppTheme.grey600)
                          : AppTheme.errorRed,
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
                value: _isOnline,
                activeColor: AppTheme.primaryGreen,
                onChanged: canGoOnline
                    ? (v) => v ? _startOnline() : _stopOnline()
                    : (v) {
                        if (v)
                          (debtBlocked
                              ? _showDebtBlockDialog
                              : _showLowCreditDialog)();
                      },
              ),
            );
          },
        ),
        const SizedBox(height: 16),
        _buildWithdrawableEarningsHomeCard(),
        const SizedBox(height: 16),
        // Alertes solde (sans carte opérationnelle — déplacée vers Courses)
        RepaintBoundary(
          child: StreamBuilder<double>(
            key: ValueKey('driver_balance_alerts_$_driverId'),
            stream: _driverId != null
                ? WalletService.watchDriverBalance(_driverId!)
                : Stream.value(0.0),
            builder: (context, snapshot) {
              final isLoading =
                  snapshot.connectionState == ConnectionState.waiting &&
                  !snapshot.hasData;
              final balance = snapshot.data ?? 0.0;
              final debtBlocked = !isLoading && balance < -_kDebtLimitFCFA;
              final lowCredit =
                  !isLoading && balance < _kMinCreditToOperate && !debtBlocked;
              if (!debtBlocked && !lowCredit) {
                return const SizedBox.shrink();
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (debtBlocked)
                    _buildDriverBalanceActionBanner(
                      icon: Icons.block_rounded,
                      title: 'Services suspendus',
                      message:
                          'Solde ${balance.toStringAsFixed(0)} FCFA. Rechargez pour reprendre.',
                      urgent: true,
                    ),
                  if (lowCredit)
                    _buildDriverBalanceActionBanner(
                      icon: Icons.account_balance_wallet_outlined,
                      title: 'Solde insuffisant',
                      message:
                          'Minimum ${_kMinCreditToOperate.toStringAsFixed(0)} FCFA pour recevoir des courses.',
                      urgent: false,
                    ),
                ],
              );
            },
          ),
        ),
        _buildDemandesAlentourCard(),
      ],
    );
  }

  /// Carte Argent retirables (Portefeuille) — Accueil + Finances (même design).
  /// Conserve la logique métier de retrait (min. 1 000 FCFA, dialog existant).
  Widget _buildWithdrawableEarningsHomeCard() {
    if (_driverId == null) return const SizedBox.shrink();
    return StreamBuilder<DriverWalletFunds>(
      key: ValueKey('driver_withdrawable_home_$_driverId'),
      stream: WalletService.watchDriverWalletFunds(_driverId!),
      builder: (context, snapshot) {
        final funds =
            snapshot.data ??
            const DriverWalletFunds(balance: 0, withdrawableEarnings: 0);
        final isLoading =
            snapshot.connectionState == ConnectionState.waiting &&
            !snapshot.hasData;
        return _buildWithdrawableEarningsCard(
          amount: funds.withdrawableEarnings,
          isLoading: isLoading,
        );
      },
    );
  }

  /// Design partagé Accueil / Finances — argent à retirer (portefeuille).
  Widget _buildWithdrawableEarningsCard({
    required double amount,
    required bool isLoading,
  }) {
    final numberFormat = NumberFormat('#,###', 'fr');
    final canWithdraw = !isLoading && !_isWithdrawing && amount >= 1000;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: canWithdraw
            ? () {
                HapticFeedbackHelper.selection();
                _requestWithdraw(amount);
              }
            : null,
        borderRadius: BorderRadius.circular(18),
        child: Ink(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF12171C), Color(0xFF1A2229)],
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.22),
                blurRadius: 18,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 16, 18),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Argent retirables (Portefeuille)',
                        style: GoogleFonts.poppins(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          color: Colors.white.withOpacity(0.72),
                          letterSpacing: 0.2,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        isLoading
                            ? '—'
                            : '${numberFormat.format(amount.round())} FCFA',
                        style: GoogleFonts.poppins(
                          fontSize: 26,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                          height: 1.1,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        canWithdraw
                            ? 'À retirer — paiements digitaux confirmés'
                            : 'Minimum 1 000 FCFA pour retirer',
                        style: GoogleFonts.poppins(
                          fontSize: 11,
                          fontWeight: FontWeight.w400,
                          color: Colors.white.withOpacity(0.55),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                AnimatedOpacity(
                  duration: const Duration(milliseconds: 200),
                  opacity: canWithdraw || _isWithdrawing ? 1 : 0.55,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: canWithdraw
                          ? AppTheme.primaryGreen
                          : Colors.white.withOpacity(0.12),
                      borderRadius: BorderRadius.circular(28),
                    ),
                    child: _isWithdrawing
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                canWithdraw ? 'Retirer' : 'Retrait',
                                style: GoogleFonts.poppins(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: Colors.white,
                                ),
                              ),
                              const SizedBox(width: 4),
                              Icon(
                                Icons.arrow_forward_rounded,
                                size: 16,
                                color: Colors.white.withOpacity(0.9),
                              ),
                            ],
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

  /// Couleur Recharger selon le solde opérationnel (ok / bas / insuffisant).
  Color _rechargeAccentForBalance(double balance, {required bool isLoading}) {
    if (isLoading) return AppTheme.accentGold;
    if (balance < 0 || balance < _kMinCreditToOperate) {
      return AppTheme.errorRed; // insuffisant
    }
    if (balance < _kMinCreditToOperate * 2) {
      return AppTheme.primaryOrange; // bas
    }
    return AppTheme.accentGold; // ok
  }

  /// Solde opérationnel (stream) — onglet Courses uniquement.
  Widget _buildOperationalBalanceStreamCard() {
    return StreamBuilder<double>(
      key: ValueKey('driver_balance_ops_$_driverId'),
      stream: _driverId != null
          ? WalletService.watchDriverBalance(_driverId!)
          : Stream.value(0.0),
      builder: (context, snapshot) {
        final isLoading =
            snapshot.connectionState == ConnectionState.waiting &&
            !snapshot.hasData;
        final balance = snapshot.data ?? 0.0;
        final isNegative = !isLoading && balance < 0;
        return _buildOperationalBalanceCard(
          balance: balance,
          isLoading: isLoading,
          isNegative: isNegative,
          compact: false,
        );
      },
    );
  }

  /// Raccourci élégant vers les demandes à l'alentour sur l'accueil
  Widget _buildDemandesAlentourCard() {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    if (!_isOnline || _currentPosition == null) {
      return Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: () => _startOnline(),
              borderRadius: BorderRadius.circular(16),
              child: Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: isDark ? AppTheme.darkCard : null,
                  gradient: isDark
                      ? null
                      : LinearGradient(
                          colors: [
                            AppTheme.accentGold.withOpacity(0.15),
                            AppTheme.accentYellow.withOpacity(0.08),
                          ],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: isDark
                        ? AppTheme.darkBorder
                        : AppTheme.accentGold.withOpacity(0.3),
                    width: 1,
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppTheme.accentGold.withOpacity(
                          isDark ? 0.25 : 0.2,
                        ),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(
                        Icons.near_me,
                        color: AppTheme.accentGold,
                        size: 28,
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Demandes à l\'alentour',
                            style: GoogleFonts.poppins(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: Theme.of(context).colorScheme.onSurface,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Passez en Disponible pour voir les courses proches',
                            style: GoogleFonts.poppins(
                              fontSize: 12,
                              color: Theme.of(
                                context,
                              ).colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Icon(
                      Icons.chevron_right,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ],
                ),
              ),
            ),
          )
          .animate()
          .fadeIn(duration: 300.ms)
          .slideY(begin: 0.05, end: 0, curve: Curves.easeOut);
    }

    return StreamBuilder<List<Booking>>(
      stream: _firestore.watchPendingBookingsNearby(
        driverLat: _currentPosition!.latitude,
        driverLng: _currentPosition!.longitude,
        radiusKm: _radiusKm,
        serviceType: _serviceType,
        excludeDriverId: _driverId,
      ),
      builder: (context, snapshot) {
        final items = snapshot.data ?? [];
        _syncNearbyPendingCount(items.length);

        _alertOnNewPendingBookings(items);

        if (items.isEmpty) {
          final isDarkEmpty = Theme.of(context).brightness == Brightness.dark;
          return Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: () => _onTabTap(1),
              borderRadius: BorderRadius.circular(16),
              child: Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: isDarkEmpty ? AppTheme.darkCard : AppTheme.grey50,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: isDarkEmpty ? AppTheme.darkBorder : AppTheme.grey200,
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: isDarkEmpty
                            ? AppTheme.darkBorder
                            : AppTheme.grey200,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(
                        Icons.location_on_outlined,
                        color: isDarkEmpty
                            ? AppTheme.darkTextTertiary
                            : AppTheme.grey500,
                        size: 28,
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Demandes à l\'alentour',
                            style: GoogleFonts.poppins(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: Theme.of(context).colorScheme.onSurface,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Aucune demande à proximité pour le moment',
                            style: GoogleFonts.poppins(
                              fontSize: 12,
                              color: isDarkEmpty
                                  ? AppTheme.darkTextSecondary
                                  : AppTheme.grey600,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Icon(
                      Icons.refresh,
                      color: isDarkEmpty
                          ? AppTheme.darkTextTertiary
                          : AppTheme.grey500,
                      size: 20,
                    ),
                  ],
                ),
              ),
            ),
          );
        }

        final first = items.first;
        final distance = _distanceToPickup(first);
        final distanceStr = distance != null
            ? DistanceFormatHelper.formatMeters(distance)
            : '';
        final firstGross = DriverBookingEarningsHelper.grossFare(first);
        final firstNet = DriverBookingEarningsHelper.estimatedNetEarnings(
          first,
          commissionPercent: _commissionPercentForBooking(first),
        );
        final firstCommission = _requiredCommissionForBooking(first);

        final isDarkCard = Theme.of(context).brightness == Brightness.dark;
        return Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                border: isDarkCard
                    ? Border.all(color: AppTheme.darkBorder)
                    : null,
                boxShadow: isDarkCard
                    ? null
                    : [
                        BoxShadow(
                          color: AppTheme.accentGold.withOpacity(0.2),
                          blurRadius: 12,
                          offset: const Offset(0, 4),
                        ),
                      ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: Material(
                  color: isDarkCard
                      ? AppTheme.darkCard
                      : Theme.of(context).colorScheme.surface,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: isDarkCard
                              ? AppTheme.darkBorder.withOpacity(0.3)
                              : null,
                          gradient: isDarkCard
                              ? null
                              : LinearGradient(
                                  colors: [
                                    AppTheme.accentGold.withOpacity(0.12),
                                    AppTheme.accentYellow.withOpacity(0.06),
                                  ],
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                ),
                        ),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: AppTheme.accentGold.withOpacity(
                                  isDarkCard ? 0.3 : 0.25,
                                ),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Icon(
                                Icons.local_taxi,
                                color: AppTheme.accentGold,
                                size: 24,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Demande proche',
                                    style: GoogleFonts.poppins(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w500,
                                      color: isDarkCard
                                          ? AppTheme.darkTextSecondary
                                          : AppTheme.grey600,
                                    ),
                                  ),
                                  Text(
                                    '${items.length} demande${items.length > 1 ? 's' : ''} à l\'alentour',
                                    style: GoogleFonts.poppins(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w700,
                                      color: Theme.of(
                                        context,
                                      ).colorScheme.onSurface,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (items.length > 1)
                              TextButton.icon(
                                onPressed: () => _onTabTap(1),
                                icon: const Icon(Icons.list, size: 18),
                                label: Text(
                                  'Voir tout',
                                  style: GoogleFonts.poppins(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _buildRequestInfoRow(
                              Icons.trip_origin,
                              first.pickupAddress,
                              maxLines: 2,
                            ),
                            const SizedBox(height: 8),
                            _buildRequestInfoRow(
                              Icons.location_on,
                              first.destinationAddress ?? 'Non précisée',
                              maxLines: 2,
                            ),
                            const SizedBox(height: 12),
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: Wrap(
                                    spacing: 8,
                                    runSpacing: 8,
                                    children: [
                                      if (distanceStr.isNotEmpty)
                                        _buildInfoChip(
                                          distanceStr,
                                          AppTheme.grey600,
                                        ),
                                      if (_serviceTypeLabel(
                                        first.serviceType,
                                      ).isNotEmpty)
                                        _buildInfoChip(
                                          _serviceTypeLabel(first.serviceType),
                                          Theme.of(
                                            context,
                                          ).colorScheme.onSurface,
                                        ),
                                      if (first.paymentMethod != null)
                                        _buildInfoChip(
                                          '💳 ${_paymentLabel(first.paymentMethod)}',
                                          AppTheme.grey600,
                                        ),
                                    ],
                                  ),
                                ),
                                if (firstNet != null)
                                  DriverRideAmountDisplay(
                                    netAmount: firstNet,
                                    grossAmount: firstGross,
                                    netFontSize: 20,
                                  ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'Commission prélevée à l\'acceptation : ${firstCommission.toStringAsFixed(0)} FCFA',
                              style: GoogleFonts.poppins(
                                fontSize: 11,
                                color: AppTheme.grey600,
                              ),
                            ),
                            const SizedBox(height: 12),
                            OutlinedButton.icon(
                              onPressed: _isAccepting
                                  ? null
                                  : () => _showPendingRequestPreview(first),
                              icon: const Icon(Icons.map_outlined, size: 20),
                              label: const Text('Voir le trajet sur la carte'),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: AppTheme.accentGold,
                                side: const BorderSide(
                                  color: AppTheme.accentGold,
                                ),
                                padding: const EdgeInsets.symmetric(
                                  vertical: 12,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                            ),
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                Expanded(
                                  child: ElevatedButton.icon(
                                    onPressed: _isAccepting
                                        ? null
                                        : () => _accept(first),
                                    icon: _isAccepting
                                        ? SizedBox(
                                            width: 20,
                                            height: 20,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                              color: Theme.of(
                                                context,
                                              ).colorScheme.onPrimary,
                                            ),
                                          )
                                        : Icon(
                                            Icons.check_circle,
                                            color: Theme.of(
                                              context,
                                            ).colorScheme.onPrimary,
                                            size: 22,
                                          ),
                                    label: Text(
                                      _isAccepting
                                          ? 'Acceptation...'
                                          : 'Prendre la course',
                                    ),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: AppTheme.accentGold,
                                      foregroundColor: Theme.of(
                                        context,
                                      ).colorScheme.onPrimary,
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 14,
                                      ),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                OutlinedButton.icon(
                                  onPressed: _isAccepting
                                      ? null
                                      : () => _reject(first),
                                  icon: const Icon(Icons.close, size: 20),
                                  label: const Text('Refuser'),
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: AppTheme.grey600,
                                    side: BorderSide(color: AppTheme.grey300),
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 14,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            )
            .animate()
            .fadeIn(duration: 280.ms)
            .slideY(begin: 0.03, end: 0, curve: Curves.easeOut);
      },
    );
  }

  Widget _buildRequestInfoRow(IconData icon, String text, {int maxLines = 1}) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: AppTheme.grey500),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: GoogleFonts.poppins(
              fontSize: 13,
              color: Theme.of(context).colorScheme.onSurface,
            ),
            maxLines: maxLines,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }

  Widget _buildInfoChip(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withOpacity(0.12),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style: GoogleFonts.poppins(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
    );
  }

  Widget _buildRidesTab() {
    if (!_isOnline || _currentPosition == null) {
      return ListView(
        padding: ResponsiveHelper.containerPadding(context),
        children: [
          _buildOperationalBalanceStreamCard(),
          const SizedBox(height: 24),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.wifi_off_rounded, size: 64, color: AppTheme.grey400),
                const SizedBox(height: 16),
                Text(
                  'Indisponible',
                  style: GoogleFonts.poppins(
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Passez en Disponible dans l\'onglet Accueil pour recevoir les demandes de course.',
                  textAlign: TextAlign.center,
                  style: GoogleFonts.poppins(
                    fontSize: 14,
                    color: AppTheme.grey600,
                  ),
                ),
              ],
            ),
          ),
        ],
      );
    }
    return StreamBuilder<List<Booking>>(
      stream: _firestore.watchPendingBookingsNearby(
        driverLat: _currentPosition!.latitude,
        driverLng: _currentPosition!.longitude,
        radiusKm: _radiusKm,
        serviceType: _serviceType,
        excludeDriverId: _driverId,
      ),
      builder: (context, snapshot) {
        final items = snapshot.data ?? [];
        _syncNearbyPendingCount(items.length);

        _alertOnNewPendingBookings(items);

        return RefreshIndicator(
          onRefresh: () async {
            final pos = await LocationService.getCurrentPosition();
            if (pos != null && mounted) {
              setState(
                () => _currentPosition = LatLng(pos.latitude, pos.longitude),
              );
            }
          },
          child: CustomScrollView(
            slivers: [
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                  child: _buildOperationalBalanceStreamCard(),
                ),
              ),
              // En-tête avec configuration du rayon
              SliverToBoxAdapter(
                child: Builder(
                  builder: (ctx) {
                    final cs = Theme.of(ctx).colorScheme;
                    final dark = cs.brightness == Brightness.dark;
                    return Container(
                      margin: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: dark ? AppTheme.darkCard : cs.surface,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: dark ? AppTheme.darkBorder : AppTheme.grey200,
                        ),
                        boxShadow: dark
                            ? null
                            : [
                                BoxShadow(
                                  color: cs.shadow.withOpacity(0.05),
                                  blurRadius: 8,
                                  offset: const Offset(0, 2),
                                ),
                              ],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(
                                Icons.tune_rounded,
                                color: AppTheme.primaryOrange,
                                size: 20,
                              ),
                              const SizedBox(width: 8),
                              Text(
                                'Filtrage',
                                style: GoogleFonts.poppins(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                  color: Theme.of(
                                    context,
                                  ).colorScheme.onSurface,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Rayon de recherche',
                                      style: GoogleFonts.poppins(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w600,
                                        color: Theme.of(
                                          context,
                                        ).colorScheme.onSurface,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      'Zone de recherche',
                                      style: GoogleFonts.poppins(
                                        fontSize: 18,
                                        fontWeight: FontWeight.w700,
                                        color: AppTheme.accentGold,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 6,
                                ),
                                decoration: BoxDecoration(
                                  color: AppTheme.accentGold.withOpacity(0.15),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  '${items.length} demande${items.length > 1 ? 's' : ''}',
                                  style: GoogleFonts.poppins(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: AppTheme.accentGold,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          SliderTheme(
                            data: SliderTheme.of(context).copyWith(
                              activeTrackColor: AppTheme.accentGold,
                              inactiveTrackColor: AppTheme.grey300,
                              thumbColor: AppTheme.accentGold,
                              overlayColor: AppTheme.accentGold.withOpacity(
                                0.2,
                              ),
                              trackHeight: 4,
                              thumbShape: const RoundSliderThumbShape(
                                enabledThumbRadius: 10,
                              ),
                            ),
                            child: Slider(
                              value: _radiusKm,
                              min: 2.0,
                              max: 25.0,
                              divisions: 23,
                              label: 'Zone',
                              onChanged: (v) async {
                                await DriverSettingsService.setRadiusKm(v);
                                if (mounted) setState(() => _radiusKm = v);
                              },
                            ),
                          ),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                'Proche',
                                style: GoogleFonts.poppins(
                                  fontSize: 11,
                                  color: dark
                                      ? AppTheme.darkTextTertiary
                                      : AppTheme.grey500,
                                ),
                              ),
                              Text(
                                'Étendue',
                                style: GoogleFonts.poppins(
                                  fontSize: 11,
                                  color: dark
                                      ? AppTheme.darkTextTertiary
                                      : AppTheme.grey500,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
              // Liste des demandes ou message vide
              if (items.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.all(32),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.search, size: 56, color: AppTheme.grey300),
                          const SizedBox(height: 16),
                          Text(
                            'Aucune demande proche',
                            style: GoogleFonts.poppins(
                              fontSize: 17,
                              fontWeight: FontWeight.w600,
                              color: Theme.of(context).colorScheme.onSurface,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Les demandes à proximité apparaîtront ici.',
                            textAlign: TextAlign.center,
                            style: GoogleFonts.poppins(
                              fontSize: 13,
                              color: AppTheme.grey600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  sliver: SliverList(
                    delegate: SliverChildBuilderDelegate(
                      (context, index) => _pendingCard(items[index]),
                      childCount: items.length,
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _pendingCard(Booking b) {
    final distance = _distanceToPickup(b);
    final requiredCommission = _requiredCommissionForBooking(b);
    final gross = DriverBookingEarningsHelper.grossFare(b);
    final net = DriverBookingEarningsHelper.estimatedNetEarnings(
      b,
      commissionPercent: _commissionPercentForBooking(b),
    );
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return InkWell(
      onTap: () => _showPendingRequestPreview(b),
      borderRadius: BorderRadius.circular(16),
      child: Card(
        margin: const EdgeInsets.only(bottom: 12),
        elevation: isDark ? 0 : 1,
        color: isDark ? AppTheme.darkCard : null,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: isDark
              ? const BorderSide(color: AppTheme.darkBorder)
              : BorderSide.none,
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: AppTheme.accentGold.withOpacity(0.15),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      Icons.local_taxi,
                      color: AppTheme.accentGold,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          RideLabelHelper.rideNameFromBooking(b),
                          style: GoogleFonts.poppins(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: Theme.of(context).colorScheme.onSurface,
                          ),
                        ),
                        if (_serviceTypeLabel(b.serviceType).isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            _serviceTypeLabel(b.serviceType),
                            style: GoogleFonts.poppins(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: AppTheme.grey600,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      if (net != null)
                        DriverRideAmountDisplay(
                          netAmount: net,
                          grossAmount: gross,
                          netFontSize: 20,
                        ),
                      if (distance != null) ...[
                        const SizedBox(height: 6),
                        _buildInfoChip(
                          DistanceFormatHelper.formatMeters(distance),
                          AppTheme.grey600,
                        ),
                      ],
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 12),
              ClientReliabilityBadge(
                clientId: b.clientId,
                clientName: b.clientName,
                compact: true,
              ),
              const SizedBox(height: 8),
              _buildRequestInfoRow(
                Icons.trip_origin,
                b.pickupAddress,
                maxLines: 2,
              ),
              const SizedBox(height: 6),
              _buildRequestInfoRow(
                Icons.location_on,
                b.destinationAddress ?? 'Non précisée',
                maxLines: 2,
              ),
              if (b.paymentMethod != null && b.paymentMethod!.isNotEmpty) ...[
                const SizedBox(height: 8),
                Row(
                  children: [
                    Icon(Icons.payment, size: 16, color: AppTheme.grey500),
                    const SizedBox(width: 6),
                    Text(
                      _paymentLabel(b.paymentMethod),
                      style: GoogleFonts.poppins(
                        fontSize: 12,
                        color: AppTheme.grey600,
                      ),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 8),
              TextButton.icon(
                onPressed: () => _showPendingRequestPreview(b),
                icon: const Icon(Icons.map_outlined, size: 18),
                label: const Text('Voir le trajet sur la carte'),
                style: TextButton.styleFrom(
                  foregroundColor: AppTheme.accentGold,
                  padding: EdgeInsets.zero,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Commission à l\'acceptation : ${requiredCommission.toStringAsFixed(0)} FCFA',
                style: GoogleFonts.poppins(
                  fontSize: 11,
                  color: AppTheme.grey600,
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    flex: 2,
                    child: ElevatedButton.icon(
                      onPressed: _isAccepting ? null : () => _accept(b),
                      icon: _isAccepting
                          ? SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Theme.of(context).colorScheme.onPrimary,
                              ),
                            )
                          : Icon(
                              Icons.check_circle,
                              color: Theme.of(context).colorScheme.onPrimary,
                              size: 20,
                            ),
                      label: Text(_isAccepting ? '...' : 'Accepter'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.accentGold,
                        foregroundColor: Theme.of(
                          context,
                        ).colorScheme.onPrimary,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  OutlinedButton.icon(
                    onPressed: _isAccepting ? null : () => _reject(b),
                    icon: const Icon(Icons.close, size: 18),
                    label: const Text('Refuser'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Theme.of(
                        context,
                      ).colorScheme.onSurfaceVariant,
                      side: BorderSide(
                        color: Theme.of(context).colorScheme.outline,
                      ),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHistoryTab() {
    if (_driverId == null) {
      return const Center(child: Text('Session introuvable'));
    }
    if (!_historyFirstEmit) {
      return const Center(
        child: CircularProgressIndicator(color: AppTheme.accentGold),
      );
    }
    final periodBookings = _historyBookings
        .where(
          (b) => DriverBookingEarningsHelper.isInPeriod(b, _activityPeriod),
        )
        .toList();
    if (_historyBookings.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.history, size: 64, color: AppTheme.grey300),
              const SizedBox(height: 16),
              Text(
                'Aucune course dans l\'historique',
                style: GoogleFonts.poppins(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                  color: Theme.of(context).colorScheme.onSurface,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Vos courses terminées et annulées apparaîtront ici.',
                textAlign: TextAlign.center,
                style: GoogleFonts.poppins(
                  fontSize: 14,
                  color: AppTheme.grey600,
                ),
              ),
            ],
          ),
        ),
      );
    }
    if (periodBookings.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.filter_list_off, size: 64, color: AppTheme.grey300),
              const SizedBox(height: 16),
              Text(
                'Aucune course sur cette période',
                style: GoogleFonts.poppins(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                  color: Theme.of(context).colorScheme.onSurface,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Changez la période ou consultez l\'onglet Accueil.',
                textAlign: TextAlign.center,
                style: GoogleFonts.poppins(
                  fontSize: 14,
                  color: AppTheme.grey600,
                ),
              ),
              const SizedBox(height: 16),
              DriverPeriodDropdown(
                value: _activityPeriod,
                onChanged: (period) {
                  setState(() => _activityPeriod = period);
                },
              ),
            ],
          ),
        ),
      );
    }
    return RepaintBoundary(child: _buildHistoryContent(periodBookings));
  }

  // Widget optimisé pour éviter les rebuilds inutiles de l'historique
  Widget _buildHistoryContent(List<Booking> bookings) {
    // Calculer les statistiques
    final completed = bookings.where((b) => b.status == 'completed').toList();
    final cancelled = bookings.where((b) => b.status == 'cancelled').toList();

    // Grouper par date
    final Map<String, List<Booking>> groupedByDate = {};
    for (final booking in bookings) {
      final date = booking.updatedAt ?? booking.createdAt ?? DateTime.now();
      String dateKey;
      if (_localeInitialized) {
        try {
          dateKey = DateFormat('yyyy-MM-dd').format(date);
        } catch (e) {
          dateKey =
              '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
        }
      } else {
        dateKey =
            '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
      }
      groupedByDate.putIfAbsent(dateKey, () => []).add(booking);
    }

    final sortedDates = groupedByDate.keys.toList()
      ..sort((a, b) => b.compareTo(a));

    return RefreshIndicator(
      onRefresh: () async {
        // Le stream se met à jour automatiquement
        await Future.delayed(const Duration(milliseconds: 500));
      },
      color: AppTheme.accentGold,
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          // En-tête avec statistiques - isolé avec RepaintBoundary pour éviter les rebuilds
          SliverToBoxAdapter(
            child: RepaintBoundary(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Activité',
                            style: GoogleFonts.poppins(
                              fontSize: 24,
                              fontWeight: FontWeight.w700,
                              color: Theme.of(context).colorScheme.onSurface,
                              letterSpacing: -0.5,
                            ),
                          ),
                        ),
                        DriverPeriodDropdown(
                          value: _activityPeriod,
                          onChanged: (period) {
                            setState(() => _activityPeriod = period);
                          },
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    // Cartes statistiques compactes
                    Row(
                      children: [
                        Expanded(
                          child: _buildHistoryStatCard(
                            'Total',
                            '${bookings.length}',
                            Icons.receipt_long,
                            AppTheme.accentGold,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _buildHistoryStatCard(
                            'Terminées',
                            '${completed.length}',
                            Icons.check_circle,
                            AppTheme.primaryGreen,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _buildHistoryStatCard(
                            'Annulées',
                            '${cancelled.length}',
                            Icons.cancel,
                            AppTheme.errorRed,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
          // Liste groupée par date
          ...sortedDates.map((dateKey) {
            final dateBookings = groupedByDate[dateKey]!;
            final date = DateTime.parse(dateKey);

            // Vérifier si c'est aujourd'hui ou hier
            final now = DateTime.now();
            final todayKey =
                '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
            final yesterday = now.subtract(const Duration(days: 1));
            final yesterdayKey =
                '${yesterday.year}-${yesterday.month.toString().padLeft(2, '0')}-${yesterday.day.toString().padLeft(2, '0')}';
            final isToday = dateKey == todayKey;
            final isYesterday = dateKey == yesterdayKey;

            String dateLabel;
            if (isToday) {
              dateLabel = 'Aujourd\'hui';
            } else if (isYesterday) {
              dateLabel = 'Hier';
            } else {
              if (_localeInitialized) {
                try {
                  dateLabel = DateFormat(
                    'EEEE d MMMM yyyy',
                    'fr_FR',
                  ).format(date);
                  dateLabel =
                      dateLabel[0].toUpperCase() + dateLabel.substring(1);
                } catch (e) {
                  // Fallback manuel
                  final weekdays = [
                    'Lundi',
                    'Mardi',
                    'Mercredi',
                    'Jeudi',
                    'Vendredi',
                    'Samedi',
                    'Dimanche',
                  ];
                  final months = [
                    'janvier',
                    'février',
                    'mars',
                    'avril',
                    'mai',
                    'juin',
                    'juillet',
                    'août',
                    'septembre',
                    'octobre',
                    'novembre',
                    'décembre',
                  ];
                  dateLabel =
                      '${weekdays[date.weekday - 1]} ${date.day} ${months[date.month - 1]} ${date.year}';
                }
              } else {
                // Fallback manuel si locale non initialisée
                final weekdays = [
                  'Lundi',
                  'Mardi',
                  'Mercredi',
                  'Jeudi',
                  'Vendredi',
                  'Samedi',
                  'Dimanche',
                ];
                final months = [
                  'janvier',
                  'février',
                  'mars',
                  'avril',
                  'mai',
                  'juin',
                  'juillet',
                  'août',
                  'septembre',
                  'octobre',
                  'novembre',
                  'décembre',
                ];
                dateLabel =
                    '${weekdays[date.weekday - 1]} ${date.day} ${months[date.month - 1]} ${date.year}';
              }
            }

            final isCollapsed = _collapsedActivityDateKeys.contains(dateKey);

            return SliverMainAxisGroup(
              slivers: [
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 20, 16, 8),
                    child: Material(
                      color: Colors.transparent,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(10),
                        onTap: () {
                          HapticFeedbackHelper.selection();
                          setState(() {
                            if (isCollapsed) {
                              _collapsedActivityDateKeys.remove(dateKey);
                            } else {
                              _collapsedActivityDateKeys.add(dateKey);
                            }
                          });
                        },
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 4,
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 4,
                                height: 20,
                                decoration: BoxDecoration(
                                  color: AppTheme.accentGold,
                                  borderRadius: BorderRadius.circular(2),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  dateLabel,
                                  style: GoogleFonts.poppins(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w700,
                                    color: Theme.of(
                                      context,
                                    ).colorScheme.onSurface,
                                  ),
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: AppTheme.grey200,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Text(
                                  '${dateBookings.length}',
                                  style: GoogleFonts.poppins(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: AppTheme.grey700,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Icon(
                                isCollapsed
                                    ? Icons.keyboard_arrow_down_rounded
                                    : Icons.keyboard_arrow_up_rounded,
                                size: 20,
                                color: AppTheme.grey600,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                if (!isCollapsed)
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                    sliver: SliverList(
                      delegate: SliverChildBuilderDelegate((context, index) {
                        final booking = dateBookings[index];
                        return RepaintBoundary(
                          key: ValueKey(
                            'booking_${booking.bookingId ?? index}_$index',
                          ),
                          child: _buildHistoryBookingCard(booking, index),
                        );
                      }, childCount: dateBookings.length),
                    ),
                  ),
                if (isCollapsed)
                  const SliverToBoxAdapter(child: SizedBox(height: 8)),
              ],
            );
          }),
          const SliverToBoxAdapter(child: SizedBox(height: 80)),
        ],
      ),
    );
  }

  Widget _buildHistoryStatCard(
    String label,
    String value,
    IconData icon,
    Color color,
  ) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withOpacity(0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(icon, size: 14, color: color),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  label,
                  style: GoogleFonts.poppins(
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.grey700,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: GoogleFonts.poppins(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHistoryBookingCard(Booking booking, int index) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final isCompleted = booking.status == 'completed';
    final isCancelled = booking.status == 'cancelled';
    final gross = DriverBookingEarningsHelper.grossFare(booking);
    final net = DriverBookingEarningsHelper.netEarnings(booking);
    final cardColor = theme.cardTheme.color ?? theme.colorScheme.surface;
    final borderColor = isCancelled
        ? (isDark ? AppTheme.darkBorder : AppTheme.grey300)
        : (isDark ? AppTheme.darkBorder : AppTheme.grey200);

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderColor, width: 1),
        boxShadow: isDark
            ? null
            : [
                BoxShadow(
                  color: Theme.of(context).colorScheme.shadow.withOpacity(0.04),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => _showHistoryBookingDetails(context, booking),
          borderRadius: BorderRadius.circular(16),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // En-tête : statut + montants
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: isCompleted
                                      ? AppTheme.primaryGreen.withOpacity(0.15)
                                      : AppTheme.errorRed.withOpacity(0.15),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  isCompleted ? 'Terminée' : 'Annulée',
                                  style: GoogleFonts.poppins(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: isCompleted
                                        ? AppTheme.primaryGreen
                                        : AppTheme.errorRed,
                                  ),
                                ),
                              ),
                              if (booking.serviceType != null) ...[
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppTheme.grey100,
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    _serviceTypeLabel(booking.serviceType),
                                    style: GoogleFonts.poppins(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: AppTheme.grey700,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            RideLabelHelper.rideNameFromBooking(booking),
                            style: GoogleFonts.poppins(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: Theme.of(context).colorScheme.onSurface,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            _formatBookingDate(booking),
                            style: GoogleFonts.poppins(
                              fontSize: 12,
                              color: AppTheme.grey600,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (isCompleted && net != null)
                      DriverRideAmountDisplay(
                        netAmount: net,
                        grossAmount: gross,
                        muted: false,
                      )
                    else if (gross != null)
                      DriverRideAmountDisplay(
                        netAmount: null,
                        grossAmount: gross,
                        muted: true,
                        netFontSize: 16,
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                // Itinéraire condensé
                _buildRequestInfoRow(
                  Icons.trip_origin,
                  booking.pickupAddress,
                  maxLines: 1,
                ),
                if (booking.destinationAddress != null) ...[
                  const SizedBox(height: 6),
                  _buildRequestInfoRow(
                    Icons.location_on,
                    booking.destinationAddress!,
                    maxLines: 1,
                  ),
                ],
                if (booking.paymentMethod != null ||
                    booking.estimatedDistance != null) ...[
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      if (booking.paymentMethod != null)
                        _buildInfoChip(
                          '💳 ${_paymentLabel(booking.paymentMethod)}',
                          driverPaymentMethodColor(booking.paymentMethod),
                        ),
                      if (booking.estimatedDistance != null)
                        _buildInfoChip(
                          '📏 ${booking.estimatedDistance!.toStringAsFixed(1)} km',
                          AppTheme.grey600,
                        ),
                      if (booking.estimatedDuration != null)
                        _buildInfoChip(
                          '⏱ ${BookingEstimateHelper.formatDurationLabel(booking.estimatedDuration)}',
                          AppTheme.grey600,
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    ).animate().fadeIn(duration: 200.ms, delay: (index * 30).ms);
  }

  String _formatBookingDate(Booking booking) {
    final date = booking.updatedAt ?? booking.createdAt ?? DateTime.now();
    final now = DateTime.now();
    final diff = now.difference(date);

    if (diff.inDays == 0) {
      if (diff.inHours == 0) {
        if (diff.inMinutes == 0) {
          return 'À l\'instant';
        }
        return 'Il y a ${diff.inMinutes} min';
      }
      return 'Il y a ${diff.inHours} h';
    } else if (diff.inDays == 1) {
      final timeStr = _localeInitialized
          ? (() {
              try {
                return DateFormat('HH:mm').format(date);
              } catch (e) {
                return '${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
              }
            })()
          : '${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
      return 'Hier à $timeStr';
    } else if (diff.inDays < 7) {
      if (_localeInitialized) {
        try {
          return DateFormat('EEEE à HH:mm', 'fr_FR').format(date);
        } catch (e) {
          final weekdays = [
            'Lundi',
            'Mardi',
            'Mercredi',
            'Jeudi',
            'Vendredi',
            'Samedi',
            'Dimanche',
          ];
          return '${weekdays[date.weekday - 1]} à ${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
        }
      } else {
        final weekdays = [
          'Lundi',
          'Mardi',
          'Mercredi',
          'Jeudi',
          'Vendredi',
          'Samedi',
          'Dimanche',
        ];
        return '${weekdays[date.weekday - 1]} à ${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
      }
    } else {
      if (_localeInitialized) {
        try {
          return DateFormat('d MMM yyyy à HH:mm', 'fr_FR').format(date);
        } catch (e) {
          final months = [
            'janv',
            'févr',
            'mars',
            'avr',
            'mai',
            'juin',
            'juil',
            'août',
            'sept',
            'oct',
            'nov',
            'déc',
          ];
          return '${date.day} ${months[date.month - 1]} ${date.year} à ${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
        }
      } else {
        final months = [
          'janv',
          'févr',
          'mars',
          'avr',
          'mai',
          'juin',
          'juil',
          'août',
          'sept',
          'oct',
          'nov',
          'déc',
        ];
        return '${date.day} ${months[date.month - 1]} ${date.year} à ${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
      }
    }
  }

  void _showHistoryBookingDetails(BuildContext context, Booking booking) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => _HistoryBookingDetailsSheet(booking: booking),
    );
  }

  Widget _buildFinancesTab() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: SegmentedButton<int>(
            segments: const [
              ButtonSegment(
                value: 0,
                label: Text('Vue d\'ensemble'),
                icon: Icon(Icons.dashboard_outlined, size: 18),
              ),
              ButtonSegment(
                value: 1,
                label: Text('Transactions'),
                icon: Icon(Icons.swap_vert, size: 18),
              ),
            ],
            selected: {_financesSegment},
            onSelectionChanged: (value) {
              HapticFeedbackHelper.selection();
              setState(() => _financesSegment = value.first);
            },
            style: ButtonStyle(
              visualDensity: VisualDensity.compact,
              textStyle: WidgetStatePropertyAll(
                GoogleFonts.poppins(fontSize: 12, fontWeight: FontWeight.w600),
              ),
            ),
          ),
        ),
        Expanded(
          child: IndexedStack(
            index: _financesSegment,
            children: [_buildFinancesOverview(), _buildFluxTab()],
          ),
        ),
      ],
    );
  }

  Widget _buildFinancesOverview() {
    if (_driverId == null) {
      return const Center(child: CircularProgressIndicator());
    }
    return StreamBuilder<DriverWalletFunds>(
      stream: WalletService.watchDriverWalletFunds(_driverId!),
      builder: (context, fundsSnap) {
        final funds =
            fundsSnap.data ??
            const DriverWalletFunds(balance: 0, withdrawableEarnings: 0);
        final isLoading =
            fundsSnap.connectionState == ConnectionState.waiting &&
            !fundsSnap.hasData;

        return ListView(
          padding: ResponsiveHelper.containerPadding(context),
          children: [
            Text(
              'Finances',
              style: GoogleFonts.poppins(
                fontSize: 22,
                fontWeight: FontWeight.w700,
                color: Theme.of(context).colorScheme.onSurface,
              ),
            ),
            const SizedBox(height: 12),
            _buildWithdrawableEarningsCard(
              amount: funds.withdrawableEarnings,
              isLoading: isLoading,
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () => _openFinancesTab(segment: 1),
                icon: const Icon(Icons.swap_vert_rounded),
                label: const Text('Voir toutes les transactions'),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildOperationalBalanceCard({
    required double balance,
    required bool isLoading,
    required bool isNegative,
    required bool compact,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accentStart = isNegative ? AppTheme.errorRed : AppTheme.accentGold;
    final accentEnd = isNegative
        ? AppTheme.errorRed.withValues(alpha: 0.65)
        : AppTheme.primaryOrange;
    final surfaceTop = isDark ? AppTheme.darkSurfaceContainer : Colors.white;
    final surfaceBottom = isNegative
        ? null
        : (isDark
              ? AppTheme.darkCard
              : const Color(0xFFFFFBF5));
    final rechargeColor = _rechargeAccentForBalance(
      balance,
      isLoading: isLoading,
    );
    final needsRecharge =
        !isLoading && (isNegative || balance < _kMinCreditToOperate);
    final lowBalance =
        !isLoading &&
        !needsRecharge &&
        balance < _kMinCreditToOperate * 2;
    final titleColor = isNegative
        ? AppTheme.errorRed
        : (isDark ? Colors.white : AppTheme.primaryBlack);
    final amountColor = isNegative
        ? AppTheme.errorRed
        : (isDark ? Colors.white : AppTheme.primaryBlack);
    final subtitleColor = needsRecharge
        ? AppTheme.errorRed
        : lowBalance
        ? AppTheme.primaryOrange
        : (isDark ? Colors.white.withOpacity(0.65) : AppTheme.grey700);
    final iconColor = isNegative
        ? AppTheme.errorRed
        : (isDark ? AppTheme.accentGold : AppTheme.primaryBlack);

    final card = Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: isNegative
            ? LinearGradient(
                colors: [
                  AppTheme.errorRed.withValues(alpha: isDark ? 0.28 : 0.18),
                  AppTheme.errorRed.withValues(alpha: isDark ? 0.12 : 0.06),
                ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              )
            : LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [surfaceTop, surfaceBottom ?? surfaceTop],
              ),
        border: Border.all(
          color: isNegative
              ? AppTheme.errorRed.withValues(alpha: 0.4)
              : accentStart.withValues(alpha: isDark ? 0.35 : 0.22),
          width: 1.5,
        ),
        boxShadow: [
          BoxShadow(
            color: accentStart.withValues(alpha: isNegative ? 0.18 : 0.14),
            blurRadius: 22,
            offset: const Offset(0, 8),
          ),
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.05),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: Stack(
          children: [
            Positioned(
              right: -28,
              top: -28,
              child: Container(
                width: 112,
                height: 112,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      accentStart.withValues(alpha: 0.2),
                      accentStart.withValues(alpha: 0),
                    ],
                  ),
                ),
              ),
            ),
            Positioned(
              left: 0,
              top: 18,
              bottom: 18,
              child: Container(
                width: 4,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(4),
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [accentStart, accentEnd],
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 16, 16),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(6),
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  colors: [
                                    accentStart.withValues(alpha: 0.22),
                                    accentEnd.withValues(alpha: 0.12),
                                  ],
                                ),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Icon(
                                Icons.account_balance_wallet_rounded,
                                size: 16,
                                color: iconColor,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              'Solde opérationnel',
                              style: GoogleFonts.poppins(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: titleColor,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        if (isLoading)
                          Container(
                                height: compact ? 26 : 32,
                                width: 140,
                                decoration: BoxDecoration(
                                  color:
                                      (isDark
                                              ? Colors.white
                                              : AppTheme.primaryBlack)
                                          .withValues(alpha: 0.08),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                              )
                              .animate(onPlay: (c) => c.repeat())
                              .shimmer(
                                duration: 1200.ms,
                                color: accentStart.withValues(alpha: 0.25),
                              )
                        else
                          Text(
                                '${balance.toStringAsFixed(0)} FCFA',
                                style: GoogleFonts.poppins(
                                  fontSize: compact ? 22 : 28,
                                  fontWeight: FontWeight.w800,
                                  color: amountColor,
                                  letterSpacing: -0.5,
                                ),
                              )
                              .animate(key: ValueKey(balance.round()))
                              .fadeIn(duration: 320.ms, curve: Curves.easeOut)
                              .slideY(
                                begin: 0.08,
                                end: 0,
                                duration: 320.ms,
                                curve: Curves.easeOut,
                              ),
                        const SizedBox(height: 4),
                        Text(
                          needsRecharge
                              ? 'Solde insuffisant — rechargez pour accepter des courses'
                              : lowBalance
                              ? 'Solde bas — pensez à recharger bientôt'
                              : 'Cet Argent vous permet d\'accepter des courses',
                          style: GoogleFonts.poppins(
                            fontSize: 11,
                            height: 1.3,
                            color: subtitleColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Column(
                    children: [
                      Material(
                            color: rechargeColor,
                            elevation: 4,
                            shadowColor: rechargeColor.withValues(alpha: 0.45),
                            borderRadius: BorderRadius.circular(14),
                            child: InkWell(
                              onTap: () {
                                HapticFeedbackHelper.light();
                                context.push('/driver-recharge');
                              },
                              borderRadius: BorderRadius.circular(14),
                              child: const Padding(
                                padding: EdgeInsets.all(11),
                                child: Icon(
                                  Icons.add_rounded,
                                  color: Colors.white,
                                  size: 24,
                                ),
                              ),
                            ),
                          )
                          .animate(onPlay: (c) => c.repeat(reverse: true))
                          .scale(
                            begin: const Offset(1, 1),
                            end: Offset(
                              needsRecharge || lowBalance ? 1.1 : 1.06,
                              needsRecharge || lowBalance ? 1.1 : 1.06,
                            ),
                            duration: Duration(
                              milliseconds: needsRecharge ? 900 : 1400,
                            ),
                            curve: Curves.easeInOut,
                          ),
                      TextButton(
                        onPressed: () => context.push('/driver-recharge'),
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        child: Text(
                          'Recharger',
                          style: GoogleFonts.poppins(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: rechargeColor,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );

    return card
        .animate()
        .fadeIn(duration: 400.ms, curve: Curves.easeOutCubic)
        .slideY(
          begin: 0.04,
          end: 0,
          duration: 400.ms,
          curve: Curves.easeOutCubic,
        );
  }

  static final _numberFormatFlux = NumberFormat('#,###', 'fr');

  Widget _buildFluxTab() {
    if (_driverId == null) {
      return const Center(child: Text('Session introuvable'));
    }
    return StreamBuilder<List<tx_model.Transaction>>(
      key: ValueKey('driver_flux_${_driverId}_$_fluxRetryKey'),
      stream: _firestore.watchDriverTransactions(_driverId!),
      builder: (context, snapshot) {
        final colorScheme = Theme.of(context).colorScheme;
        final isDark = colorScheme.brightness == Brightness.dark;

        if (snapshot.hasError) {
          return ListView(
            padding: ResponsiveHelper.containerPadding(context),
            children: [
              Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: Text(
                  'Transactions',
                  style: GoogleFonts.poppins(
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                    color: colorScheme.onSurface,
                  ),
                ),
              ),
              Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    vertical: 48,
                    horizontal: 24,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.cloud_off,
                        size: 48,
                        color: colorScheme.outline,
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'Impossible de charger les transactions.',
                        style: GoogleFonts.poppins(
                          fontSize: 15,
                          color: colorScheme.onSurfaceVariant,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Vérifiez votre connexion puis réessayez.',
                        style: GoogleFonts.poppins(
                          fontSize: 13,
                          color: colorScheme.onSurfaceVariant.withOpacity(0.8),
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 24),
                      TextButton.icon(
                        onPressed: () {
                          if (mounted) setState(() => _fluxRetryKey++);
                        },
                        icon: const Icon(Icons.refresh, size: 20),
                        label: const Text('Réessayer'),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        }

        final list = snapshot.data ?? [];
        final isLoading =
            snapshot.connectionState == ConnectionState.waiting && list.isEmpty;

        final movements = List<tx_model.Transaction>.from(list);

        int _sortTx(tx_model.Transaction a, tx_model.Transaction b) {
          final ad = a.timestamp ?? a.createdAt ?? DateTime(1970);
          final bd = b.timestamp ?? b.createdAt ?? DateTime(1970);
          return bd.compareTo(ad);
        }

        movements.sort(_sortTx);

        if (isLoading) {
          return ListView(
            padding: ResponsiveHelper.containerPadding(context),
            children: [
              Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: Text(
                  'Transactions',
                  style: GoogleFonts.poppins(
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                    color: colorScheme.onSurface,
                  ),
                ),
              ),
              const SizedBox(height: 24),
              Center(
                child: Padding(
                  padding: const EdgeInsets.all(32),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(
                        width: 32,
                        height: 32,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.5,
                          color: colorScheme.primary,
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'Chargement…',
                        style: GoogleFonts.poppins(
                          fontSize: 14,
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        }

        return ListView(
          padding: ResponsiveHelper.containerPadding(context),
          children: [
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                'Transactions',
                style: GoogleFonts.poppins(
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                  color: colorScheme.onSurface,
                ),
              ),
            ),
            _FluxSection(
              title: 'Historique',
              color: AppTheme.accentGold,
              transactions: movements,
              numberFormat: _numberFormatFlux,
              isDark: isDark,
              colorScheme: colorScheme,
              driverId: _driverId,
              paymentLabelBuilder: _paymentLabel,
              typeFilter: _fluxTypeFilter,
              onTypeFilterChanged: (value) {
                setState(() => _fluxTypeFilter = value);
              },
              collapsedDateKeys: _collapsedFluxDateKeys,
              onToggleDateCollapsed: (dateKey) {
                setState(() {
                  if (_collapsedFluxDateKeys.contains(dateKey)) {
                    _collapsedFluxDateKeys.remove(dateKey);
                  } else {
                    _collapsedFluxDateKeys.add(dateKey);
                  }
                });
              },
            ),
            if (movements.isEmpty)
              Center(
                child: Padding(
                  padding: const EdgeInsets.all(32),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.trending_up,
                        size: 64,
                        color: colorScheme.outline,
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'Aucune transaction pour le moment',
                        style: GoogleFonts.poppins(
                          fontSize: 16,
                          color: colorScheme.onSurfaceVariant,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                ),
              ),
            const SizedBox(height: 24),
            if (_driverId != null)
              DriverRideInvoicesSection(driverId: _driverId!),
            const SizedBox(height: 24),
          ],
        );
      },
    );
  }

  void _showMenu(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final theme = Theme.of(ctx);
        final onSurface = theme.colorScheme.onSurface;
        final onSurfaceVariant = theme.colorScheme.onSurfaceVariant;
        return Container(
          decoration: BoxDecoration(
            color: theme.colorScheme.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
          ),
          child: SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ListTile(
                  leading: Icon(Icons.person_outline, color: onSurface),
                  title: Text(
                    'Mon compte',
                    style: GoogleFonts.poppins(
                      color: onSurface,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  onTap: () {
                    HapticFeedbackHelper.selection();
                    Navigator.pop(ctx);
                    _openAccountSettings();
                  },
                ),
                ListTile(
                  leading: Icon(Icons.folder_outlined, color: onSurface),
                  title: Text(
                    'Mes documents',
                    style: GoogleFonts.poppins(
                      color: onSurface,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  subtitle: Text(
                    'Permis, carte nationale, véhicule',
                    style: GoogleFonts.poppins(
                      fontSize: 12,
                      color: onSurfaceVariant,
                    ),
                  ),
                  onTap: () {
                    HapticFeedbackHelper.selection();
                    Navigator.pop(ctx);
                    context.push('/driver-documents');
                  },
                ),
                ListTile(
                  leading: Icon(
                    Icons.account_balance_wallet_outlined,
                    color: onSurface,
                  ),
                  title: Text(
                    'Finances',
                    style: GoogleFonts.poppins(
                      color: onSurface,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  subtitle: Text(
                    'Solde, transactions et retraits',
                    style: GoogleFonts.poppins(
                      fontSize: 12,
                      color: onSurfaceVariant,
                    ),
                  ),
                  onTap: () {
                    HapticFeedbackHelper.selection();
                    Navigator.pop(ctx);
                    _openFinancesTab();
                  },
                ),
                ListTile(
                  leading: Icon(Icons.tune_rounded, color: onSurface),
                  title: Text(
                    'Prise de course',
                    style: GoogleFonts.poppins(
                      color: onSurface,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  subtitle: Text(
                    'Rayon, sons, vibration',
                    style: GoogleFonts.poppins(
                      fontSize: 12,
                      color: onSurfaceVariant,
                    ),
                  ),
                  onTap: () {
                    HapticFeedbackHelper.selection();
                    Navigator.pop(ctx);
                    context.push('/driver-settings');
                  },
                ),
                ListTile(
                  leading: Icon(Icons.settings_outlined, color: onSurface),
                  title: Text(
                    'Paramètres généraux',
                    style: GoogleFonts.poppins(
                      color: onSurface,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  onTap: () {
                    HapticFeedbackHelper.selection();
                    Navigator.pop(ctx);
                    context.push('/settings');
                  },
                ),
                ListTile(
                  leading: Icon(Icons.logout, color: AppTheme.errorRed),
                  title: Text(
                    'Déconnexion',
                    style: GoogleFonts.poppins(
                      color: AppTheme.errorRed,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  onTap: () {
                    Navigator.pop(ctx);
                    _logout();
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _showNotifications(BuildContext context) {
    final hasSession = (_driverId != null && _driverId!.trim().isNotEmpty) ||
        (_driverPhoneE164 != null && _driverPhoneE164!.trim().isNotEmpty);
    if (!hasSession) return;
    HapticFeedbackHelper.light();
    showNotificationInboxSheet(
      context: context,
      role: NotificationInboxRole.driver,
      firestore: _firestore,
      driverId: _driverId,
      driverPhoneE164: _driverPhoneE164,
    );
  }
}

class _HistoryBookingDetailsSheet extends StatelessWidget {
  final Booking booking;

  const _HistoryBookingDetailsSheet({required this.booking});

  String _serviceTypeLabel(String? s) {
    if (s == null || s.isEmpty) return '';
    switch (s.toLowerCase()) {
      case 'simple':
        return 'Simple';
      case 'standard':
        return 'Standard';
      case 'vip':
        return 'VIP';
      default:
        return s;
    }
  }

  String _paymentLabel(String? p) {
    if (p == null || p.isEmpty) return '—';
    switch (p.toLowerCase()) {
      case 'cash':
        return 'Espèces';
      case 'wallet':
        return 'Wallet';
      case 'nita':
        return 'NITA';
      case 'amana':
        return 'AMANA';
      default:
        return p;
    }
  }

  String _formatFullDate(DateTime? date) {
    if (date == null) return '—';
    try {
      // Essayer d'utiliser DateFormat avec gestion d'erreur
      return DateFormat('EEEE d MMMM yyyy à HH:mm', 'fr_FR').format(date);
    } catch (e) {
      // Fallback manuel si erreur de formatage ou locale non initialisée
      final weekdays = [
        'Lundi',
        'Mardi',
        'Mercredi',
        'Jeudi',
        'Vendredi',
        'Samedi',
        'Dimanche',
      ];
      final months = [
        'janvier',
        'février',
        'mars',
        'avril',
        'mai',
        'juin',
        'juillet',
        'août',
        'septembre',
        'octobre',
        'novembre',
        'décembre',
      ];
      return '${weekdays[date.weekday - 1]} ${date.day} ${months[date.month - 1]} ${date.year} à ${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isCompleted = booking.status == 'completed';
    final isCancelled = booking.status == 'cancelled';
    final gross = DriverBookingEarningsHelper.grossFare(booking);
    final commission = DriverBookingEarningsHelper.commission(booking);
    final net = DriverBookingEarningsHelper.netEarnings(booking);
    final eventDate = booking.updatedAt ?? booking.createdAt;

    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).padding.bottom + 16,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Handle bar
          Container(
            margin: const EdgeInsets.only(top: 12, bottom: 8),
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: theme.dividerColor,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // En-tête
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              RideLabelHelper.rideNameFromBooking(booking),
                              style: GoogleFonts.poppins(
                                fontSize: 22,
                                fontWeight: FontWeight.w700,
                                color: theme.colorScheme.onSurface,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 6,
                                  ),
                                  decoration: BoxDecoration(
                                    color: isCompleted
                                        ? AppTheme.primaryGreen.withOpacity(
                                            0.15,
                                          )
                                        : AppTheme.errorRed.withOpacity(0.15),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    isCompleted ? 'Terminée' : 'Annulée',
                                    style: GoogleFonts.poppins(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                      color: isCompleted
                                          ? AppTheme.primaryGreen
                                          : AppTheme.errorRed,
                                    ),
                                  ),
                                ),
                                if (booking.serviceType != null)
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 6,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppTheme.grey100,
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Text(
                                      _serviceTypeLabel(booking.serviceType),
                                      style: GoogleFonts.poppins(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                        color: AppTheme.grey700,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                            if (eventDate != null) ...[
                              const SizedBox(height: 8),
                              Text(
                                _formatFullDate(eventDate),
                                style: GoogleFonts.poppins(
                                  fontSize: 13,
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                  if (isCompleted && net != null && gross != null) ...[
                    const SizedBox(height: 20),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            AppTheme.primaryGreen.withOpacity(0.12),
                            AppTheme.accentGold.withOpacity(0.08),
                          ],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: AppTheme.primaryGreen.withOpacity(0.25),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Votre gain net',
                            style: GoogleFonts.poppins(
                              fontSize: 13,
                              color: AppTheme.grey700,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${net.round()} FCFA',
                            style: GoogleFonts.poppins(
                              fontSize: 32,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.primaryGreen,
                            ),
                          ),
                          const SizedBox(height: 12),
                          _buildEarningsBreakdownRow(
                            context,
                            'Montant course (client)',
                            '${gross.round()} FCFA',
                          ),
                          const SizedBox(height: 6),
                          _buildEarningsBreakdownRow(
                            context,
                            'Commission Dréba',
                            '-${commission.round()} FCFA',
                            valueColor: AppTheme.errorRed,
                          ),
                        ],
                      ),
                    ),
                  ] else if (gross != null) ...[
                    const SizedBox(height: 16),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        'Course : ${gross.round()} FCFA',
                        style: GoogleFonts.poppins(
                          fontSize: 14,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 24),
                  // Adresses
                  _buildDetailSection(context, 'Itinéraire', Icons.route, [
                    _buildDetailRow(
                      context,
                      Icons.trip_origin,
                      'Départ',
                      booking.pickupAddress,
                    ),
                    if (booking.destinationAddress != null)
                      _buildDetailRow(
                        context,
                        Icons.location_on,
                        'Destination',
                        booking.destinationAddress!,
                      ),
                  ]),
                  const SizedBox(height: 20),
                  // Infos essentielles
                  _buildDetailSection(context, 'Détails', Icons.info_outline, [
                    if (booking.estimatedDistance != null)
                      _buildDetailRow(
                        context,
                        Icons.straighten,
                        'Distance',
                        '${booking.estimatedDistance!.toStringAsFixed(1)} km',
                      ),
                    if (booking.estimatedDuration != null)
                      _buildDetailRow(
                        context,
                        Icons.timer,
                        'Durée',
                        BookingEstimateHelper.formatDurationLabel(
                          booking.estimatedDuration,
                        ),
                      ),
                    if (booking.paymentMethod != null)
                      _buildDetailRow(
                        context,
                        Icons.payment,
                        'Paiement',
                        _paymentLabel(booking.paymentMethod),
                      ),
                    if (booking.clientName != null)
                      _buildDetailRow(
                        context,
                        Icons.person,
                        'Client',
                        booking.clientName!,
                      ),
                  ]),
                  if (isCancelled &&
                      (booking.cancelReason != null ||
                          booking.cancelReasonCustom != null)) ...[
                    const SizedBox(height: 20),
                    _buildDetailSection(
                      context,
                      'Annulation',
                      Icons.cancel_outlined,
                      [
                        if (booking.cancelReasonCustom != null)
                          _buildDetailRow(
                            context,
                            Icons.description,
                            'Raison',
                            booking.cancelReasonCustom!,
                          )
                        else if (booking.cancelReason != null)
                          _buildDetailRow(
                            context,
                            Icons.description,
                            'Raison',
                            booking.cancelReason!,
                          ),
                        if (booking.cancelledAt != null)
                          _buildDetailRow(
                            context,
                            Icons.calendar_today,
                            'Date',
                            _formatFullDate(booking.cancelledAt),
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEarningsBreakdownRow(
    BuildContext context,
    String label,
    String value, {
    Color? valueColor,
  }) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: GoogleFonts.poppins(fontSize: 13, color: AppTheme.grey600),
        ),
        Text(
          value,
          style: GoogleFonts.poppins(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: valueColor ?? Theme.of(context).colorScheme.onSurface,
          ),
        ),
      ],
    );
  }

  Widget _buildDetailSection(
    BuildContext context,
    String title,
    IconData icon,
    List<Widget> children,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, size: 20, color: AppTheme.accentGold),
            const SizedBox(width: 8),
            Text(
              title,
              style: GoogleFonts.poppins(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: Theme.of(context).colorScheme.onSurface,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppTheme.grey50,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppTheme.grey200),
          ),
          child: Column(children: children),
        ),
      ],
    );
  }

  Widget _buildDetailRow(
    BuildContext context,
    IconData icon,
    String label,
    String value,
  ) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: AppTheme.grey600),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: GoogleFonts.poppins(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.grey600,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  value,
                  style: GoogleFonts.poppins(
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _KeepAliveTab extends StatefulWidget {
  final Widget child;
  const _KeepAliveTab({required this.child});
  @override
  State<_KeepAliveTab> createState() => _KeepAliveTabState();
}

class _KeepAliveTabState extends State<_KeepAliveTab>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;
  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}

class _FluxSection extends StatelessWidget {
  const _FluxSection({
    required this.title,
    required this.color,
    required this.transactions,
    required this.numberFormat,
    required this.isDark,
    required this.colorScheme,
    this.driverId,
    this.paymentLabelBuilder,
    this.typeFilter,
    required this.onTypeFilterChanged,
    required this.collapsedDateKeys,
    required this.onToggleDateCollapsed,
  });

  final String title;
  final Color color;
  final List<tx_model.Transaction> transactions;
  final NumberFormat numberFormat;
  final bool isDark;
  final ColorScheme colorScheme;
  final String? driverId;
  final String Function(String?)? paymentLabelBuilder;
  final String? typeFilter;
  final ValueChanged<String?> onTypeFilterChanged;
  final Set<String> collapsedDateKeys;
  final ValueChanged<String> onToggleDateCollapsed;

  static const List<({String? value, String label})> _filterOptions = [
    (value: null, label: 'Tous'),
    (value: 'commission', label: 'Commissions'),
    (value: 'commission_refund', label: 'Remboursements commissions'),
    (value: 'recharge', label: 'Recharges'),
    (value: 'withdrawal', label: 'Retraits'),
    (value: 'ride_credit', label: 'Gains course'),
    (value: 'ride_debit', label: 'Débits course'),
    (value: 'penalty', label: 'Pénalités'),
  ];

  /// Couleurs du petit libellé mode de paiement (Transactions).
  static Color _paymentMethodColor(String? method) =>
      driverPaymentMethodColor(method);

  /// Types qui représentent une sortie d'argent : affichés en rouge avec signe moins.
  /// Commission = toujours un prélèvement (sortie). commission_refund = entrée si amount > 0.
  static bool _isDeductionType(String type, double amount) {
    switch (type) {
      case 'withdrawal':
      case 'penalty':
      case 'driver_penalty':
      case 'ride_debit':
        return true;
      case 'commission':
        return true; // Prélèvement commission = toujours une sortie (affiché avec -)
      case 'commission_refund':
        return amount < 0;
      default:
        return false;
    }
  }

  static String _labelForType(String type) {
    switch (type) {
      case 'recharge':
        return 'Recharge';
      case 'ride_credit':
        return 'Gain course';
      case 'withdrawal':
        return 'Retrait';
      case 'penalty':
      case 'driver_penalty':
        return 'Pénalité';
      case 'ride_debit':
        return 'Débit course';
      case 'commission':
        return 'Commission';
      case 'commission_refund':
        return 'Remboursement commission';
      default:
        return type;
    }
  }

  static String _labelForStatus(String status) {
    switch (status) {
      case 'completed':
        return 'Terminé';
      case 'pending':
        return 'En attente';
      case 'approved':
        return 'Approuvé';
      case 'rejected':
        return 'Refusé';
      case 'cancelled':
        return 'Annulé';
      case 'failed':
        return 'Échoué';
      default:
        return status.isNotEmpty ? status : '—';
    }
  }

  /// Affiche le solde ops seulement s'il a bougé, ou s'il n'y a pas de snapshot gains.
  static bool _shouldShowOperationalBalance(tx_model.Transaction t) {
    if (t.balanceBefore == null || t.balanceAfter == null) return false;
    final opsChanged = (t.balanceBefore! - t.balanceAfter!).abs() > 0.009;
    if (opsChanged) return true;
    final hasGains =
        t.withdrawableBefore != null && t.withdrawableAfter != null;
    // Retrait / gains : ne pas afficher un solde ops plat trompeur.
    if (t.type == 'withdrawal' || t.type == 'ride_credit') {
      return !hasGains;
    }
    return !hasGains;
  }

  static bool _shouldShowWithdrawableBalance(tx_model.Transaction t) {
    return t.withdrawableBefore != null && t.withdrawableAfter != null;
  }

  static String _receiptTitleForType(String type) {
    switch (type) {
      case 'recharge':
        return "Reçu de recharge";
      case 'withdrawal':
        return "Reçu de retrait";
      case 'penalty':
      case 'driver_penalty':
        return "Reçu de pénalité";
      case 'ride_credit':
        return "Reçu de gain de course";
      case 'ride_debit':
        return "Reçu de débit";
      case 'commission':
        return "Reçu de commission";
      case 'commission_refund':
        return "Reçu de remboursement commission";
      default:
        return "Reçu d'opération";
    }
  }

  static bool _matchesFilter(String type, String? filter) {
    if (filter == null) return true;
    if (filter == 'penalty') {
      return type == 'penalty' || type == 'driver_penalty';
    }
    return type == filter;
  }

  static String _dateKeyFor(DateTime date) {
    final y = date.year.toString().padLeft(4, '0');
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  static String _dateLabelFor(DateTime date) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final target = DateTime(date.year, date.month, date.day);
    final diff = today.difference(target).inDays;
    if (diff == 0) return "Aujourd'hui";
    if (diff == 1) return 'Hier';
    const weekdays = [
      'Lundi',
      'Mardi',
      'Mercredi',
      'Jeudi',
      'Vendredi',
      'Samedi',
      'Dimanche',
    ];
    const months = [
      'janvier',
      'février',
      'mars',
      'avril',
      'mai',
      'juin',
      'juillet',
      'août',
      'septembre',
      'octobre',
      'novembre',
      'décembre',
    ];
    return '${weekdays[date.weekday - 1]} ${date.day} ${months[date.month - 1]} ${date.year}';
  }

  static void _showTransactionDetail(
    BuildContext context,
    tx_model.Transaction t,
    NumberFormat numberFormat,
    String? driverId,
  ) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final isDeduction = _isDeductionType(t.type, t.amount);
    final displayAmount = isDeduction && t.amount > 0 ? -t.amount : t.amount;
    final amountColor = displayAmount < 0
        ? AppTheme.errorRed
        : AppTheme.primaryGreen;
    final sheetBg = isDark ? AppTheme.darkSurfaceContainer : Colors.white;
    final titleColor = theme.colorScheme.onSurface;
    final secondaryColor = isDark
        ? AppTheme.darkTextSecondary
        : AppTheme.grey600;
    final canCancelWithdrawal = driverId != null &&
        driverId.isNotEmpty &&
        t.type == 'withdrawal' &&
        t.status == 'pending' &&
        (t.transactionId != null && t.transactionId!.isNotEmpty ||
            (t.withdrawalId != null && t.withdrawalId!.isNotEmpty));

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) {
        var cancelling = false;
        return StatefulBuilder(
          builder: (ctx, setModalState) => Container(
            padding: EdgeInsets.only(
              left: 20,
              right: 20,
              top: 20,
              bottom: MediaQuery.of(ctx).padding.bottom + 24,
            ),
            decoration: BoxDecoration(
              color: sheetBg,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(20),
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 20),
                    decoration: BoxDecoration(
                      color: isDark ? AppTheme.darkBorder : AppTheme.grey300,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                Text(
                  'Détail de l\'opération',
                  style: GoogleFonts.poppins(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: titleColor,
                  ),
                ),
                const SizedBox(height: 16),
                _detailRow(ctx, 'Type', _labelForType(t.type), titleColor),
                _detailRow(
                  ctx,
                  'Date',
                  t.timestamp != null
                      ? DateFormat(
                          'dd/MM/yyyy à HH:mm',
                          'fr',
                        ).format(t.timestamp!)
                      : (t.createdAt != null
                            ? DateFormat(
                                'dd/MM/yyyy à HH:mm',
                                'fr',
                              ).format(t.createdAt!)
                            : '—'),
                  secondaryColor,
                ),
                _detailRow(
                  ctx,
                  'Montant',
                  '${displayAmount < 0 ? '' : '+'}${numberFormat.format(displayAmount.round())} FCFA',
                  amountColor,
                  isAmount: true,
                ),
                if (_shouldShowWithdrawableBalance(t)) ...[
                  _detailRow(
                    ctx,
                    'Gains retirables avant',
                    '${numberFormat.format(t.withdrawableBefore!.round())} FCFA',
                    secondaryColor,
                  ),
                  _detailRow(
                    ctx,
                    'Gains retirables après',
                    '${numberFormat.format(t.withdrawableAfter!.round())} FCFA',
                    amountColor,
                  ),
                ],
                if (_shouldShowOperationalBalance(t)) ...[
                  _detailRow(
                    ctx,
                    'Solde op. avant',
                    '${numberFormat.format(t.balanceBefore!.round())} FCFA',
                    secondaryColor,
                  ),
                  _detailRow(
                    ctx,
                    'Solde op. après',
                    '${numberFormat.format(t.balanceAfter!.round())} FCFA',
                    amountColor,
                  ),
                ],
                if (t.status.isNotEmpty)
                  _detailRow(
                    ctx,
                    'Statut',
                    _labelForStatus(t.status),
                    secondaryColor,
                  ),
                if (t.paymentMethod != null && t.paymentMethod!.isNotEmpty)
                  _detailRow(ctx, 'Moyen', t.paymentMethod!, secondaryColor),
                if (canCancelWithdrawal) ...[
                  const SizedBox(height: 8),
                  Text(
                    'Vous pouvez annuler tant que le retrait n\'est pas approuvé. Les gains seront remis dans « Argent retirables ».',
                    style: GoogleFonts.poppins(
                      fontSize: 12,
                      color: secondaryColor,
                      height: 1.35,
                    ),
                  ),
                ],
                const SizedBox(height: 24),
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    if (canCancelWithdrawal)
                      SizedBox(
                        child: OutlinedButton.icon(
                          onPressed: cancelling
                              ? null
                              : () async {
                                  final confirmed = await showDialog<bool>(
                                    context: ctx,
                                    builder: (dCtx) => AlertDialog(
                                      title: Text(
                                        'Annuler le retrait ?',
                                        style: GoogleFonts.poppins(
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      content: Text(
                                        'La demande de ${numberFormat.format(t.amount.round())} FCFA sera annulée et les gains seront de nouveau disponibles.',
                                        style: GoogleFonts.poppins(
                                          fontSize: 14,
                                        ),
                                      ),
                                      actions: [
                                        TextButton(
                                          onPressed: () =>
                                              Navigator.pop(dCtx, false),
                                          child: const Text('Non'),
                                        ),
                                        FilledButton(
                                          onPressed: () =>
                                              Navigator.pop(dCtx, true),
                                          style: FilledButton.styleFrom(
                                            backgroundColor: AppTheme.errorRed,
                                          ),
                                          child: const Text('Oui, annuler'),
                                        ),
                                      ],
                                    ),
                                  );
                                  if (confirmed != true || !ctx.mounted) {
                                    return;
                                  }
                                  setModalState(() => cancelling = true);
                                  HapticFeedbackHelper.medium();
                                  final ok = await FirestoreService()
                                      .cancelDriverWithdrawalForTransaction(
                                    driverId: driverId,
                                    transactionId: t.transactionId ?? '',
                                    withdrawalId: t.withdrawalId,
                                  );
                                  if (!ctx.mounted) return;
                                  if (ok) {
                                    Navigator.pop(ctx);
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text(
                                          'Retrait annulé. Gains remis dans Argent retirables.',
                                          style: GoogleFonts.poppins(),
                                        ),
                                        backgroundColor:
                                            AppTheme.primaryGreen,
                                      ),
                                    );
                                  } else {
                                    setModalState(() => cancelling = false);
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text(
                                          'Impossible d\'annuler ce retrait (déjà traité ou introuvable).',
                                          style: GoogleFonts.poppins(),
                                        ),
                                        backgroundColor: AppTheme.errorRed,
                                      ),
                                    );
                                  }
                                },
                          icon: cancelling
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.cancel_outlined, size: 20),
                          label: Text(
                            cancelling
                                ? 'Annulation…'
                                : 'Annuler la demande',
                          ),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppTheme.errorRed,
                            side: const BorderSide(color: AppTheme.errorRed),
                          ),
                        ),
                      ),
                    SizedBox(
                      child: FilledButton.icon(
                        onPressed: () {
                          final statusLabel = _labelForStatus(t.status);
                          TransactionReceiptWidget.showReceiptDialog(
                            context,
                            data: TransactionReceiptData(
                              receiptTitle: _receiptTitleForType(t.type),
                              operationType: _labelForType(t.type),
                              amount: displayAmount,
                              dateTime: t.timestamp ??
                                  t.createdAt ??
                                  DateTime.now(),
                              statusLabel: statusLabel,
                              paymentMethod: t.paymentMethod,
                              reference: t.transactionId,
                              bookingId: t.bookingId,
                              beneficiaryName: null,
                              isDebit: isDeduction,
                              balanceBefore: _shouldShowOperationalBalance(t)
                                  ? t.balanceBefore
                                  : null,
                              balanceAfter: _shouldShowOperationalBalance(t)
                                  ? t.balanceAfter
                                  : null,
                              withdrawableBefore:
                                  _shouldShowWithdrawableBalance(t)
                                  ? t.withdrawableBefore
                                  : null,
                              withdrawableAfter:
                                  _shouldShowWithdrawableBalance(t)
                                  ? t.withdrawableAfter
                                  : null,
                            ),
                          );
                        },
                        icon: const Icon(Icons.receipt_long, size: 20),
                        label: const Text('Télécharger le reçu'),
                        style: FilledButton.styleFrom(
                          backgroundColor: theme.colorScheme.primary,
                          foregroundColor: theme.colorScheme.onPrimary,
                        ),
                      ),
                    ),
                    if (driverId != null &&
                        (t.type == 'withdrawal' ||
                            t.type == 'recharge' ||
                            t.type == 'ride_credit'))
                      SizedBox(
                        child: OutlinedButton.icon(
                          onPressed: () {
                            Navigator.pop(ctx);
                            context.go(
                              '/driver-dashboard?tab=2&financesSegment=1',
                            );
                          },
                          icon: const Icon(
                            Icons.account_balance_wallet,
                            size: 20,
                          ),
                          label: const Text('Portefeuille'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: theme.colorScheme.primary,
                            side: BorderSide(
                              color: theme.colorScheme.primary,
                            ),
                          ),
                        ),
                      ),
                    TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: Text(
                        'Fermer',
                        style: GoogleFonts.poppins(color: secondaryColor),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  static Widget _detailRow(
    BuildContext context,
    String label,
    String value,
    Color valueColor, {
    bool isAmount = false,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 140,
            child: Text(
              '$label :',
              style: GoogleFonts.poppins(
                fontSize: 13,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: GoogleFonts.poppins(
                fontSize: 14,
                fontWeight: isAmount ? FontWeight.w700 : FontWeight.w500,
                color: valueColor,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTransactionRow(BuildContext context, tx_model.Transaction t) {
    final date = t.timestamp ?? t.createdAt;
    final dateStr = date != null
        ? DateFormat('HH:mm', 'fr').format(date)
        : '—';
    final isDeduction = _isDeductionType(t.type, t.amount);
    final displayAmount = isDeduction && t.amount > 0 ? -t.amount : t.amount;
    final amountColor = displayAmount < 0
        ? AppTheme.errorRed
        : AppTheme.primaryGreen;
    final sign = displayAmount < 0 ? '' : '+';
    return InkWell(
      onTap: () {
        HapticFeedbackHelper.selection();
        _showTransactionDetail(context, t, numberFormat, driverId);
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 12),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _labelForType(t.type),
                    style: GoogleFonts.poppins(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: colorScheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    dateStr,
                    style: GoogleFonts.poppins(
                      fontSize: 12,
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                  if (t.type == 'withdrawal' &&
                      t.status.isNotEmpty &&
                      t.status != 'completed') ...[
                    const SizedBox(height: 2),
                    Text(
                      _labelForStatus(t.status),
                      style: GoogleFonts.poppins(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: t.status == 'pending'
                            ? AppTheme.warningOrange
                            : t.status == 'cancelled' || t.status == 'rejected'
                            ? AppTheme.errorRed
                            : colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                  if (t.paymentMethod != null &&
                      t.paymentMethod!.trim().isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      paymentLabelBuilder != null
                          ? paymentLabelBuilder!(t.paymentMethod)
                          : t.paymentMethod!,
                      style: GoogleFonts.poppins(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: _paymentMethodColor(t.paymentMethod),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            Text(
              '$sign${numberFormat.format(displayAmount.round())} FCFA',
              style: GoogleFonts.poppins(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: amountColor,
              ),
            ),
            const SizedBox(width: 4),
            Icon(
              Icons.chevron_right,
              size: 20,
              color: colorScheme.onSurfaceVariant,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDateSeparator({
    required String dateKey,
    required String dateLabel,
    required int count,
    required bool isCollapsed,
  }) {
    // Noir + 10 % orange (clair) / blanc + 10 % orange (sombre)
    final dateBase =
        isDark ? colorScheme.onSurface : AppTheme.primaryBlack;
    final dateColor = Color.alphaBlend(
      AppTheme.accentGold.withValues(alpha: 0.10),
      dateBase,
    );

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: () {
          HapticFeedbackHelper.selection();
          onToggleDateCollapsed(dateKey);
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 8),
          child: Row(
            children: [
              Container(
                width: 3,
                height: 20,
                decoration: BoxDecoration(
                  color: color.withOpacity(isDark ? 0.95 : 0.85),
                  borderRadius: BorderRadius.circular(1.5),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  dateLabel,
                  style: GoogleFonts.poppins(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: dateColor,
                    letterSpacing: 0.15,
                  ),
                ),
              ),
              Text(
                '$count',
                style: GoogleFonts.poppins(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(width: 4),
              Icon(
                isCollapsed
                    ? Icons.keyboard_arrow_down_rounded
                    : Icons.keyboard_arrow_up_rounded,
                size: 20,
                color: colorScheme.onSurfaceVariant.withOpacity(
                  isDark ? 0.85 : 0.75,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showFilterSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final theme = Theme.of(ctx);
        return Container(
          decoration: BoxDecoration(
            color: theme.colorScheme.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
          ),
          child: SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
                  child: Text(
                    'Filtrer par nature',
                    style: GoogleFonts.poppins(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: theme.colorScheme.onSurface,
                    ),
                  ),
                ),
                for (final option in _filterOptions)
                  ListTile(
                    dense: true,
                    title: Text(
                      option.label,
                      style: GoogleFonts.poppins(
                        fontSize: 14,
                        fontWeight: typeFilter == option.value
                            ? FontWeight.w600
                            : FontWeight.w500,
                      ),
                    ),
                    trailing: typeFilter == option.value
                        ? Icon(
                            Icons.check_rounded,
                            size: 20,
                            color: theme.colorScheme.primary,
                          )
                        : null,
                    onTap: () {
                      HapticFeedbackHelper.selection();
                      Navigator.pop(ctx);
                      onTypeFilterChanged(option.value);
                    },
                  ),
                const SizedBox(height: 8),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    if (transactions.isEmpty) return const SizedBox.shrink();

    final filtered = transactions
        .where((t) => _matchesFilter(t.type, typeFilter))
        .toList();

    final grouped = <String, List<tx_model.Transaction>>{};
    final dateByKey = <String, DateTime>{};
    for (final t in filtered) {
      final date = t.timestamp ?? t.createdAt ?? DateTime(1970);
      final key = _dateKeyFor(date);
      grouped.putIfAbsent(key, () => <tx_model.Transaction>[]).add(t);
      dateByKey.putIfAbsent(key, () => DateTime(date.year, date.month, date.day));
    }
    final dateKeys = grouped.keys.toList()..sort((a, b) => b.compareTo(a));

    final filterLabel = _filterOptions
        .firstWhere(
          (o) => o.value == typeFilter,
          orElse: () => (value: null, label: 'Tous'),
        )
        .label;

    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () {
                  HapticFeedbackHelper.selection();
                  _showFilterSheet(context);
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 6,
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.filter_list_rounded,
                        size: 20,
                        color: typeFilter != null
                            ? color
                            : colorScheme.onSurface,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          typeFilter == null ? title : filterLabel,
                          style: GoogleFonts.poppins(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: typeFilter != null
                                ? color
                                : colorScheme.onSurface,
                          ),
                        ),
                      ),
                      Icon(
                        Icons.keyboard_arrow_down_rounded,
                        size: 22,
                        color: typeFilter != null
                            ? color
                            : colorScheme.onSurfaceVariant,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (filtered.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 24),
              child: Center(
                child: Text(
                  'Aucune transaction pour ce filtre',
                  style: GoogleFonts.poppins(
                    fontSize: 13,
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            )
          else
            for (final dateKey in dateKeys) ...[
              _buildDateSeparator(
                dateKey: dateKey,
                dateLabel: _dateLabelFor(dateByKey[dateKey]!),
                count: grouped[dateKey]!.length,
                isCollapsed: collapsedDateKeys.contains(dateKey),
              ),
              Divider(
                height: 1,
                thickness: 0.5,
                color: colorScheme.outline.withOpacity(0.18),
              ),
              if (!collapsedDateKeys.contains(dateKey))
                for (var i = 0; i < grouped[dateKey]!.length; i++) ...[
                  _buildTransactionRow(context, grouped[dateKey]![i]),
                  if (i < grouped[dateKey]!.length - 1)
                    Divider(
                      height: 1,
                      color: colorScheme.outline.withOpacity(0.12),
                    ),
                ],
              const SizedBox(height: 6),
            ],
        ],
      ),
    );
  }
}
