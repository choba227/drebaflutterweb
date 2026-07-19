import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/utils/booking_navigation_helper.dart';
import '../../../../core/utils/booking_route_guard.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:intl/intl.dart';

import '../../../../core/models/booking_model.dart';
import '../../../../core/models/driver_model.dart';
import '../../../../core/models/client_model.dart';
import '../../../../core/utils/app_navigation_helper.dart';
import '../../../../core/services/pricing_service.dart';
import '../../../../core/services/growth_campaign_service.dart';
import '../../../../core/services/firestore_service.dart';
import '../../../../core/services/session_logout_service.dart';
import '../../../../core/services/notification_service.dart';
import '../../../../core/services/session_service.dart';
import '../../../../core/models/client_wallet_snapshot.dart';
import '../../../../core/services/wallet_service.dart';
import '../../../../core/utils/firestore_stream_cache.dart';
import '../../../../core/services/client_scoring_service.dart';
import '../../../../core/widgets/common/score_badge.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../reservation/presentation/widgets/cancel_booking_dialog.dart';
import '../../../../core/utils/haptic_feedback_helper.dart';
import '../../../../core/routing/route_observer.dart';
import '../../../../core/utils/responsive_helper.dart';
import '../../../../core/widgets/dreba_vehicle_image.dart';
import '../../../../core/widgets/connectivity_banner.dart';
import '../../../../core/widgets/driver_blocked_overlay.dart';
import '../../../../core/widgets/outstanding_regularization_banner.dart';
import '../../../../core/widgets/notification_bell_listener.dart';
import '../../../../core/widgets/ride_in_app_toast.dart';
import '../../../../core/widgets/skeleton_loading.dart';
import '../../../../core/widgets/ride_receipt_export.dart';
import '../../../../core/widgets/theme_shortcut_button.dart';
import '../../../../core/utils/ride_label_helper.dart';
import '../../../reservation/presentation/pages/reservation_uber_flow_page.dart';
import 'lost_items_page.dart';

class ClientDashboardPage extends StatefulWidget {
  const ClientDashboardPage({
    super.key,
    this.initialTabIndex = 0,
    this.reservationFlowKey = 0,
  });

  final int initialTabIndex;

  /// Nonce URL pour réinitialiser le flux réservation après annulation.
  final int reservationFlowKey;

  /// Compatibilité liens/notifications avec l'ancienne barre à 6 onglets.
  static int normalizeTabIndex(int legacyTab) {
    switch (legacyTab) {
      case 0:
        return 0; // Accueil
      case 1:
        return 0; // Favoris → accueil
      case 2:
        return 1; // Portefeuille
      case 3:
        return 2; // Historique
      case 4:
        return 2; // Objets perdus → historique
      case 5:
        return 3; // Profil
      default:
        return legacyTab.clamp(0, 3);
    }
  }

  @override
  State<ClientDashboardPage> createState() => _ClientDashboardPageState();
}

class _ClientDashboardPageState extends State<ClientDashboardPage>
    with SingleTickerProviderStateMixin, RouteAware {
  final _firestore = FirestoreService();
  late TabController _tabController;

  String? _clientPhoneE164;
  String? _clientId; // UID ou phone8 pour lookup portefeuille/transactions
  bool _isLoadingSession = true;

  // Filtre des réservations (all, pending, accepted, in_progress, completed, cancelled)
  String _bookingFilter = 'all';
  final Set<String> _collapsedHistoryDateKeys = <String>{};

  /// Dernière liste de réservations affichée (évite écran de chargement au refresh / reconnexion stream).
  List<Booking>? _cachedBookings;

  Stream<List<Booking>>? _bookingsStream;
  Stream<ClientWalletSnapshot>? _walletSnapshotStream;
  String? _streamsPhoneKey;
  String? _streamsClientIdKey;
  String? _streamsWalletKey;
  Client? _clientData;
  StreamSubscription<Client?>? _clientSubscription;
  StreamSubscription<List<Booking>>? _activeBookingGuardSub;
  NotificationBellListener? _notificationBellListener;
  int _unreadNotificationCount = 0;
  String? _notificationBellSessionKey;

  String? _trackedActiveBookingId;
  String? _trackedActiveBookingStatus;
  String? _trackedActiveRideStatus;

  /// Incrémenté au retour d'un parcours course pour réinitialiser l'accueil réservation.
  late int _reservationFlowResetKey;

  ModalRoute<void>? _currentRoute;

  void _agentDebugLog(
    String hypothesisId,
    String location,
    String message, {
    Map<String, dynamic>? data,
  }) {
    try {
      final payload = <String, dynamic>{
        'hypothesisId': hypothesisId,
        'location': location,
        'message': message,
        'data': data ?? const <String, dynamic>{},
        'timestamp': DateTime.now().millisecondsSinceEpoch,
      };
      File('/opt/cursor/logs/debug.log').writeAsStringSync(
        '${jsonEncode(payload)}\n',
        mode: FileMode.append,
        flush: true,
      );
    } catch (_) {}
  }

  @override
  void initState() {
    super.initState();
    _reservationFlowResetKey = widget.reservationFlowKey;
    final index = ClientDashboardPage.normalizeTabIndex(widget.initialTabIndex);
    _tabController = TabController(length: 4, vsync: this, initialIndex: index);
    // #region agent log
    _agentDebugLog(
      'A',
      'client_dashboard_page.dart:initState',
      'Dashboard initialized with tab params',
      data: {
        'initialTabIndex': widget.initialTabIndex,
        'normalizedIndex': index,
        'reservationFlowKey': widget.reservationFlowKey,
      },
    );
    // #endregion
    // Écouter les changements d'onglet pour forcer le rebuild de l'IndexedStack
    _tabController.addListener(() {
      if (mounted) {
        setState(() {});
      }
    });
    _initialLoad();
  }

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
  void didUpdateWidget(ClientDashboardPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    // #region agent log
    _agentDebugLog(
      'A',
      'client_dashboard_page.dart:didUpdateWidget',
      'Dashboard widget updated',
      data: {
        'oldInitialTabIndex': oldWidget.initialTabIndex,
        'newInitialTabIndex': widget.initialTabIndex,
        'controllerIndex': _tabController.index,
        'oldReservationFlowKey': oldWidget.reservationFlowKey,
        'newReservationFlowKey': widget.reservationFlowKey,
      },
    );
    // #endregion
    if (widget.initialTabIndex != oldWidget.initialTabIndex) {
      final targetIndex = ClientDashboardPage.normalizeTabIndex(
        widget.initialTabIndex,
      );
      if (_tabController.index != targetIndex) {
        _tabController.index = targetIndex;
      }
    }
    if (widget.reservationFlowKey != oldWidget.reservationFlowKey &&
        widget.reservationFlowKey != 0) {
      _reservationFlowResetKey = widget.reservationFlowKey;
    }
  }

  @override
  void dispose() {
    if (_currentRoute != null) routeObserver.unsubscribe(this);
    _clientSubscription?.cancel();
    _activeBookingGuardSub?.cancel();
    _notificationBellListener?.dispose();
    _notificationBellListener = null;
    _tabController.dispose();
    super.dispose();
  }

  @override
  void didPopNext() {
    // Retour sur l'accueil : libérer focus et rafraîchir la session (profil modifié, etc.)
    if (!mounted) return;
    FocusManager.instance.primaryFocus?.unfocus();
    _initialLoad();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) FocusManager.instance.primaryFocus?.unfocus();
    });
  }

  /// Chargement initial : session client.
  Future<void> _initialLoad() async {
    final phone = await SessionService.getClientPhoneE164();
    final explicitClientId = await SessionService.getClientId();
    final phone8 = phone != null
        ? phone.replaceAll('+227', '').replaceAll(RegExp(r'\D'), '')
        : null;
    final resolvedClientId =
        explicitClientId ??
        (phone8 != null && phone8.isNotEmpty ? phone8 : null);
    if (!mounted) return;
    final sessionChanged =
        phone != _clientPhoneE164 || resolvedClientId != _clientId;
    if (sessionChanged) {
      _cachedBookings = null;
      _streamsPhoneKey = null;
      _streamsClientIdKey = null;
      _streamsWalletKey = null;
      _bookingsStream = null;
      _walletSnapshotStream = null;
      FirestoreStreamCache.invalidatePrefix('client_bookings');
      FirestoreStreamCache.invalidatePrefix('client_wallet');
    }
    setState(() {
      _clientPhoneE164 = phone;
      _clientId = resolvedClientId;
      _isLoadingSession = false;
    });
    if (phone != null && phone.isNotEmpty) {
      await NotificationService.requestNotificationPermission();
      await NotificationService.saveTokenToClient(
        phone,
        clientId: resolvedClientId,
      );
    }
    if (resolvedClientId != null || (phone != null && phone.isNotEmpty)) {
      unawaited(
        WalletService.prepareClientWalletSession(
          clientId: resolvedClientId,
          phoneE164: phone,
        ),
      );
    }
    _bindFirestoreStreams();
    _bindClientProfileStream();
    _bindActiveBookingGuard();
    _bindNotificationBell();
    if (resolvedClientId != null) {
      unawaited(_deliverGrowthCampaigns(resolvedClientId, phone));
    }
  }

  void _bindNotificationBell() {
    final phone = _clientPhoneE164;
    final clientId = _clientId;
    if ((phone == null || phone.isEmpty) &&
        (clientId == null || clientId.isEmpty)) {
      _notificationBellListener?.dispose();
      _notificationBellListener = null;
      _notificationBellSessionKey = null;
      if (_unreadNotificationCount != 0 && mounted) {
        setState(() => _unreadNotificationCount = 0);
      }
      return;
    }

    final sessionKey = '${phone ?? ''}|${clientId ?? ''}';
    if (_notificationBellSessionKey == sessionKey &&
        _notificationBellListener != null) {
      return;
    }
    _notificationBellSessionKey = sessionKey;

    _notificationBellListener?.dispose();
    _notificationBellListener = NotificationBellListener(
      stream: _firestore.watchClientNotificationsForSession(
        clientPhoneE164: phone,
        clientId: clientId,
      ),
      onUnreadCountChanged: (count) {
        if (!mounted || count == _unreadNotificationCount) return;
        setState(() => _unreadNotificationCount = count);
      },
      onNewNotification: ({required title, required body}) {
        if (!mounted) return;
        RideInAppToast.showNotification(
          context,
          title: title,
          body: body,
          onOpen: () => _showNotifications(context),
        );
      },
    )..start();
  }

  Widget _notificationBellButton({
    required Color color,
    required double iconSize,
    required VoidCallback onPressed,
    EdgeInsetsGeometry? padding,
    BoxConstraints? constraints,
  }) {
    final icon = Icon(
      Icons.notifications_outlined,
      color: color,
      size: iconSize,
    );
    return IconButton(
      icon: _unreadNotificationCount > 0
          ? Badge(
              label: Text(
                _unreadNotificationCount > 9
                    ? '9+'
                    : '$_unreadNotificationCount',
                style: const TextStyle(fontSize: 10),
              ),
              child: icon,
            )
          : icon,
      onPressed: onPressed,
      padding: padding,
      constraints: constraints,
    );
  }

  Future<void> _deliverGrowthCampaigns(String clientId, String? phone) async {
    var hasAirport = false;
    final bookings = _cachedBookings;
    if (bookings != null) {
      for (final b in bookings) {
        if (PricingService.isAirportRideFromAddresses(
          pickupAddress: b.pickupAddress,
          destinationAddress: b.destinationAddress,
        )) {
          hasAirport = true;
          break;
        }
      }
    }
    await GrowthCampaignService.deliverEligibleCampaigns(
      clientId: clientId,
      clientPhone: phone,
      hasAirportHistory: hasAirport,
    );
  }

  void _bindActiveBookingGuard() {
    final phone = _clientPhoneE164;
    final clientId = _clientId;
    if ((phone == null || phone.isEmpty) &&
        (clientId == null || clientId.isEmpty)) {
      return;
    }
    _activeBookingGuardSub?.cancel();
    _activeBookingGuardSub = _firestore
        .watchClientActiveBookingsGuard(
          clientId: clientId,
          clientPhoneE164: phone,
        )
        .listen(_handleActiveBookingNavigation);
  }

  bool _isOnRideFlowRoute() {
    final path = GoRouter.of(context).routerDelegate.state.uri.path;
    return BookingNavigationHelper.isClientRideFlowPath(path);
  }

  void _handleActiveBookingNavigation(List<Booking> bookings) {
    if (!mounted) return;

    final active =
        bookings
            .where(
              (b) =>
                  b.bookingId != null &&
                  (b.status == 'pending' ||
                      b.status == 'accepted' ||
                      b.status == 'in_progress'),
            )
            .toList()
          ..sort((a, b) {
            final aPri = (a.status == 'accepted' || a.status == 'in_progress')
                ? 0
                : 1;
            final bPri = (b.status == 'accepted' || b.status == 'in_progress')
                ? 0
                : 1;
            return aPri.compareTo(bPri);
          });

    if (active.isEmpty) {
      _trackedActiveBookingId = null;
      _trackedActiveBookingStatus = null;
      _trackedActiveRideStatus = null;
      return;
    }

    final booking =
        BookingRouteGuard.pickMostRecentActive(active) ?? active.first;
    final id = booking.bookingId!;
    final status = booking.status;
    final rideStatus = booking.rideStatus ?? '';
    if (_isOnRideFlowRoute()) {
      _trackedActiveBookingId = id;
      _trackedActiveBookingStatus = status;
      _trackedActiveRideStatus = rideStatus;
      return;
    }

    if (_trackedActiveBookingId == id &&
        _trackedActiveBookingStatus == status &&
        _trackedActiveRideStatus == rideStatus) {
      return;
    }

    _trackedActiveBookingId = id;
    _trackedActiveBookingStatus = status;
    _trackedActiveRideStatus = rideStatus;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (_isOnRideFlowRoute()) return;
      if (status == 'accepted' || status == 'in_progress') {
        final route = BookingNavigationHelper.clientRouteForBooking(booking);
        if (route != null) context.go(route);
      } else {
        context.go('/driver-selection/$id');
      }
    });
  }

  void _bindClientProfileStream() {
    final clientId = _clientId;
    if (clientId == null || clientId.isEmpty) return;
    _clientSubscription?.cancel();
    _clientSubscription = _firestore.watchClient(clientId).listen((client) {
      if (!mounted) return;
      setState(() => _clientData = client);
    });
  }

  void _bindFirestoreStreams() {
    final phone = _clientPhoneE164;
    final clientId = _clientId;
    if ((phone == null || phone.isEmpty) &&
        (clientId == null || clientId.isEmpty)) {
      return;
    }

    final resolvedClientId =
        clientId ??
        (phone != null
            ? phone.replaceAll('+227', '').replaceAll(RegExp(r'\D'), '')
            : '');

    if (phone != null && phone.isNotEmpty && _streamsPhoneKey != phone) {
      _streamsPhoneKey = phone;
      _bookingsStream = FirestoreStreamCache.getOrCreate(
        'client_bookings:$phone',
        () => _firestore.watchClientBookingsByPhone(phone),
      );
    } else if ((phone == null || phone.isEmpty) &&
        resolvedClientId.isNotEmpty &&
        _streamsClientIdKey != resolvedClientId) {
      _streamsClientIdKey = resolvedClientId;
      _bookingsStream = FirestoreStreamCache.getOrCreate(
        'client_bookings_id:$resolvedClientId',
        () => _firestore.watchClientBookings(resolvedClientId),
      );
    }

    final walletCanonical = WalletService.canonicalClientWalletId(
      clientId: clientId ?? resolvedClientId,
      phoneE164: phone,
    );
    final walletKey = walletCanonical ?? '';
    if (walletKey.isNotEmpty && _streamsWalletKey != walletKey) {
      _streamsWalletKey = walletKey;
      _walletSnapshotStream = FirestoreStreamCache.getOrCreate(
        'client_wallet:$walletKey',
        () => WalletService.watchClientWalletForSession(
          clientId: clientId ?? resolvedClientId,
          phoneE164: phone,
        ),
      );
    }
  }

  void _onTabTap(int index) {
    if (_tabController.index == index) return;
    HapticFeedbackHelper.selection();
    _tabController.animateTo(index);
  }

  Future<void> _logout() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Déconnexion'),
        content: const Text('Voulez-vous vraiment vous déconnecter ?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Déconnexion'),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;

    await SessionLogoutService.logout();
    _cachedBookings = null;
    _streamsPhoneKey = null;
    _streamsClientIdKey = null;
    _streamsWalletKey = null;
    _bookingsStream = null;
    _walletSnapshotStream = null;
    FirestoreStreamCache.clear();
    if (!mounted) return;
    AppNavigationHelper.logout(context);
  }

  Future<void> _cancelBooking(Booking b) async {
    final id = b.bookingId;
    if (id == null) return;
    final result = await showCancelBookingDialog(context);
    if (result.confirmed != true) return;

    final penaltyResult = await _firestore.cancelBooking(
      id,
      cancelReason: result.reason,
      cancelReasonCustom: result.reasonCustom,
      cancelledBy: 'client',
    );
    if (!mounted) return;
    final penaltyText =
        penaltyResult?.userMessage ?? 'Aucune pénalité appliquée.';
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Réservation annulée. $penaltyText'),
        duration: const Duration(seconds: 4),
        backgroundColor: AppTheme.errorRed,
      ),
    );
  }

  void _rebookFromHistory(Booking b) {
    Map<String, dynamic>? pickup;
    final pLoc = b.pickupLocation;
    final lat = pLoc['lat'] ?? pLoc['latitude'];
    final lng = pLoc['lng'] ?? pLoc['longitude'];
    if (lat != null && lng != null) {
      pickup = {
        'latitude': (lat as num).toDouble(),
        'longitude': (lng as num).toDouble(),
        'address': b.pickupAddress,
      };
    }
    Map<String, dynamic>? destination;
    final dLoc = b.destinationLocation;
    if (dLoc != null) {
      final lat = dLoc['lat'] ?? dLoc['latitude'];
      final lng = dLoc['lng'] ?? dLoc['longitude'];
      if (lat != null && lng != null) {
        destination = {
          'latitude': (lat as num).toDouble(),
          'longitude': (lng as num).toDouble(),
          'address': b.destinationAddress ?? 'Destination',
        };
      }
    }
    context.push(
      '/reservation',
      extra: {
        if (pickup != null) 'initialPickup': pickup,
        if (destination != null) 'initialDestination': destination,
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final phone = _clientPhoneE164;
    final scaffoldBg = Theme.of(context).scaffoldBackgroundColor;

    return Scaffold(
      backgroundColor: scaffoldBg,
      body: Stack(
        children: [
          SafeArea(
            child: Column(
              children: [
                const ConnectivityBanner(),
                if (_tabController.index != 0) _buildHeader(),
                Expanded(
                  child: _isLoadingSession
                      ? const SkeletonPageLoading(message: 'Chargement...')
                      : phone == null
                      ? Padding(
                          padding: const EdgeInsets.all(20),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                'Session introuvable',
                                style: GoogleFonts.poppins(
                                  fontSize: 24,
                                  fontWeight: FontWeight.w600,
                                  color: Theme.of(
                                    context,
                                  ).colorScheme.onSurface,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                'Veuillez vous reconnecter pour voir vos réservations.',
                                style: GoogleFonts.poppins(
                                  fontSize: 16,
                                  color: Theme.of(
                                    context,
                                  ).colorScheme.onSurfaceVariant,
                                ),
                              ),
                              const SizedBox(height: 24),
                              SizedBox(
                                width: double.infinity,
                                child: ElevatedButton(
                                  onPressed: () =>
                                      AppNavigationHelper.openClientLogin(
                                        context,
                                      ),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: Theme.of(
                                      context,
                                    ).colorScheme.primary,
                                    foregroundColor: Theme.of(
                                      context,
                                    ).colorScheme.onPrimary,
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 16,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                  ),
                                  child: Text(
                                    'Se connecter',
                                    style: GoogleFonts.poppins(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        )
                      : StreamBuilder<List<Booking>>(
                          key: ValueKey(phone),
                          stream:
                              _bookingsStream ??
                              _firestore.watchClientBookingsByPhone(phone),
                          builder: (context, snapshot) {
                            // #region agent log
                            _agentDebugLog(
                              'B',
                              'client_dashboard_page.dart:StreamBuilder',
                              'Bookings snapshot received',
                              data: {
                                'tabIndex': _tabController.index,
                                'connectionState':
                                    snapshot.connectionState.name,
                                'hasData': snapshot.hasData,
                                'hasError': snapshot.hasError,
                                'dataLength': snapshot.data?.length ?? -1,
                                'hasCachedBookings': _cachedBookings != null,
                              },
                            );
                            // #endregion
                            if (!snapshot.hasData &&
                                snapshot.connectionState ==
                                    ConnectionState.waiting) {
                              if (_cachedBookings != null) {
                                return _buildTabsContent(_cachedBookings!);
                              }
                              // Garder l'accueil (carte) visible pendant la reconnexion Firestore.
                              return _buildTabsContent(const []);
                            }
                            // En reconnexion / refresh : garder le contenu en cache au lieu d'afficher le spinner (évite "retour accueil")
                            if (snapshot.connectionState ==
                                    ConnectionState.waiting &&
                                _cachedBookings != null) {
                              return _buildTabsContent(_cachedBookings!);
                            }
                            if (snapshot.hasError) {
                              return Center(
                                child: Text(
                                  'Erreur: ${snapshot.error}',
                                  style: GoogleFonts.poppins(
                                    color: AppTheme.errorRed,
                                  ),
                                ),
                              );
                            }

                            final bookings = snapshot.data ?? [];
                            if (snapshot.hasData) _cachedBookings = bookings;
                            return _buildTabsContent(bookings);
                          },
                        ),
                ),
              ],
            ),
          ),
          if (_clientData?.isBlocked == true)
            Positioned.fill(
              child: AccountBlockedOverlay(
                userRole: 'client',
                blockMessage: _clientData?.blockMessage,
                blockReason: _clientData?.blockReason,
                userId: _clientId,
                userName: _clientData?.fullName,
                userPhone: _clientPhoneE164 ?? _clientData?.phone,
                cancellationCount:
                    (_clientData?.blockMeta?['cancellationCount'] as num?)
                        ?.toInt(),
                lastBookingId: _clientData?.blockMeta?['lastBookingId']
                    ?.toString(),
                lastCancelReason: _clientData?.blockMeta?['lastCancelReason']
                    ?.toString(),
              ),
            ),
        ],
      ),
      // Bottom Navigation Bar - Toujours visible
      bottomNavigationBar: _buildBottomNavigationBar(context),
    );
  }

  Widget _buildTabsContent(List<Booking> bookings) {
    // #region agent log
    _agentDebugLog(
      'C',
      'client_dashboard_page.dart:_buildTabsContent',
      'Building tabs content',
      data: {
        'tabIndex': _tabController.index,
        'bookingsLength': bookings.length,
        'reservationFlowResetKey': _reservationFlowResetKey,
      },
    );
    // #endregion
    return Stack(
      children: [
        Positioned.fill(
          child: IndexedStack(
            key: const PageStorageKey<String>('client_dashboard_tabs'),
            index: _tabController.index,
            sizing: StackFit.expand,
            children: [
              RepaintBoundary(
                child: ReservationUberFlowPage(
                  key: ValueKey('reservation_flow_$_reservationFlowResetKey'),
                  embeddedInDashboard: true,
                  notificationUnreadCount: _unreadNotificationCount,
                  onNotificationsPressed: () => _showNotifications(context),
                  onFavoritesPressed: () => context.push('/favorites'),
                  profilePhotoUrl: _clientData?.profilePhotoUrl,
                  onProfilePressed: _openClientProfile,
                ),
              ),
              _buildWalletTab(),
              _buildBookingsTab(bookings),
              _buildSettingsTab(),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _openClientProfile() async {
    HapticFeedbackHelper.light();
    await context.push('/client-profile-edit');
    if (!mounted) return;
    await _initialLoad();
  }

  Widget _buildHeaderProfileButton({required Color iconColor}) {
    final photoUrl = _clientData?.profilePhotoUrl?.trim();
    final hasPhoto = photoUrl != null && photoUrl.isNotEmpty;
    return IconButton(
      tooltip: 'Mon profil',
      onPressed: _openClientProfile,
      icon: CircleAvatar(
        radius: 18,
        backgroundColor: AppTheme.accentGold.withValues(alpha: 0.25),
        backgroundImage:
            hasPhoto ? CachedNetworkImageProvider(photoUrl) : null,
        child: hasPhoto
            ? null
            : Icon(Icons.person, color: iconColor, size: 22),
      ),
    );
  }

  Widget _buildHeader() {
    return LayoutBuilder(
      builder: (context, _) {
        final horizontalPadding = ResponsiveHelper.horizontalPadding(context);
        final verticalPadding = ResponsiveHelper.verticalPadding(context);
        final titleSize = ResponsiveHelper.titleFontSize(context);
        final iconSize = ResponsiveHelper.iconSize(context);
        final theme = Theme.of(context);
        final isDark = theme.brightness == Brightness.dark;
        final headerBg = theme.colorScheme.surface;
        final headerFg = isDark
            ? AppTheme.darkAccentYellow
            : AppTheme.primaryBlack;
        final titleColor = theme.colorScheme.onSurface;

        return Container(
          padding: EdgeInsets.fromLTRB(
            horizontalPadding,
            verticalPadding * 1.2,
            horizontalPadding,
            verticalPadding * 0.8,
          ),
          decoration: BoxDecoration(
            color: headerBg,
            boxShadow: isDark ? null : ResponsiveHelper.cardShadows(context),
            border: isDark
                ? Border(
                    bottom: BorderSide(color: AppTheme.darkBorder, width: 1),
                  )
                : null,
          ),
          child: Row(
            children: [
              IconButton(
                icon: Icon(Icons.menu, color: headerFg, size: iconSize),
                onPressed: () {
                  HapticFeedbackHelper.light();
                  _showMenu(context);
                },
                padding: EdgeInsets.all(horizontalPadding * 0.3),
                constraints: BoxConstraints(
                  minWidth: iconSize + horizontalPadding * 0.6,
                  minHeight: iconSize + horizontalPadding * 0.6,
                ),
              ),
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'Mon Compte',
                      style: GoogleFonts.poppins(
                        fontSize: (titleSize * 0.85).clamp(16.0, 20.0),
                        fontWeight: FontWeight.w700,
                        color: titleColor,
                        letterSpacing: -0.3,
                        height: 1.2,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ),
              const Spacer(),
              const ThemeShortcutButton(),
              _notificationBellButton(
                color: headerFg,
                iconSize: iconSize,
                onPressed: () {
                  HapticFeedbackHelper.light();
                  _showNotifications(context);
                },
                padding: EdgeInsets.all(horizontalPadding * 0.3),
                constraints: BoxConstraints(
                  minWidth: iconSize + horizontalPadding * 0.6,
                  minHeight: iconSize + horizontalPadding * 0.6,
                ),
              ),
              _buildHeaderProfileButton(iconColor: headerFg),
            ],
          ),
        );
      },
    );
  }

  Widget _buildBottomNavigationBar(BuildContext context) {
    return AnimatedBuilder(
      animation: _tabController,
      builder: (context, _) {
        return LayoutBuilder(
          builder: (context, _) {
            final double navHeight = ResponsiveHelper.bottomNavHeight(
              context,
            ).clamp(56.0, 88.0);
            final navPadding = ResponsiveHelper.bottomNavPadding(context);
            final currentIndex = _tabController.index;

            final colorScheme = Theme.of(context).colorScheme;
            final isDark = Theme.of(context).brightness == Brightness.dark;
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
              child: SafeArea(
                top: false,
                child: Container(
                  height: navHeight,
                  padding: navPadding,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: _buildNavItem(
                          context,
                          icon: Icons.home_outlined,
                          activeIcon: Icons.home_rounded,
                          label: 'Accueil',
                          isActive: currentIndex == 0,
                          onTap: () => _onTabTap(0),
                        ),
                      ),
                      Expanded(
                        child: _buildNavItem(
                          context,
                          icon: Icons.receipt_outlined,
                          activeIcon: Icons.receipt_rounded,
                          label: 'Activité',
                          isActive: currentIndex == 2,
                          onTap: () => _onTabTap(2),
                        ),
                      ),
                      Expanded(
                        child: _buildNavItem(
                          context,
                          icon: Icons.account_balance_wallet_outlined,
                          activeIcon: Icons.account_balance_wallet_rounded,
                          label: 'Portefeuille',
                          isActive: currentIndex == 1,
                          onTap: () => _onTabTap(1),
                        ),
                      ),
                      Expanded(
                        child: _buildNavItem(
                          context,
                          icon: Icons.person_outline_rounded,
                          activeIcon: Icons.person_rounded,
                          label: 'Compte',
                          isActive: currentIndex == 3,
                          onTap: () => _onTabTap(3),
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
    );
  }

  /// Item bottom bar style Uber/Heetch : outline → filled rounded, sans pastille lourde.
  Widget _buildNavItem(
    BuildContext context, {
    required IconData icon,
    IconData? activeIcon,
    required String label,
    required bool isActive,
    required VoidCallback onTap,
  }) {
    return LayoutBuilder(
      builder: (context, _) {
        final iconSize = ResponsiveHelper.iconSize(
          context,
          small: 24,
          medium: 26,
          large: 28,
        );
        final isVerySmall = ResponsiveHelper.isVerySmallScreen(context);
        final colorScheme = Theme.of(context).colorScheme;
        final activeColor = colorScheme.primary;
        final inactiveColor = colorScheme.onSurfaceVariant.withValues(
          alpha: 0.85,
        );

        return InkWell(
          onTap: () {
            HapticFeedbackHelper.selection();
            onTap();
          },
          splashColor: activeColor.withValues(alpha: 0.08),
          highlightColor: Colors.transparent,
          borderRadius: BorderRadius.circular(16),
          child: AnimatedOpacity(
            duration: const Duration(milliseconds: 180),
            opacity: isActive ? 1 : 0.92,
            child: Padding(
              padding: EdgeInsets.symmetric(vertical: isVerySmall ? 4 : 6),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    AnimatedScale(
                      scale: isActive ? 1.06 : 1.0,
                      duration: const Duration(milliseconds: 180),
                      curve: Curves.easeOutCubic,
                      child: Icon(
                        isActive ? (activeIcon ?? icon) : icon,
                        color: isActive ? activeColor : inactiveColor,
                        size: iconSize,
                      ),
                    ),
                    SizedBox(height: isVerySmall ? 3 : 5),
                    Text(
                      label,
                      style: GoogleFonts.poppins(
                        fontSize: isVerySmall ? 10 : 11,
                        fontWeight:
                            isActive ? FontWeight.w600 : FontWeight.w500,
                        letterSpacing: isActive ? 0 : 0.1,
                        color: isActive ? activeColor : inactiveColor,
                        height: 1.1,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _bookingCard(Booking b, {int? displayIndex}) {
    final status = (b.status).toLowerCase();
    final canCancel =
        status == 'pending' || status == 'accepted' || status == 'in_progress';
    final isCancelled = status == 'cancelled';

    Color statusColor = AppTheme.grey500;
    if (status == 'completed') {
      statusColor = AppTheme.primaryOrange;
    } else if (status == 'cancelled')
      statusColor = AppTheme.errorRed;
    else if (status == 'in_progress')
      statusColor = AppTheme.accentOrange;
    else if (status == 'accepted')
      statusColor = AppTheme.primaryOrange;

    return LayoutBuilder(
      builder: (context, _) {
        final borderRadius = ResponsiveHelper.borderRadius(context);
        final padding = ResponsiveHelper.spacing(context);
        final bodySize = ResponsiveHelper.bodyFontSize(context);

        final theme = Theme.of(context);
        final isDarkTheme = theme.brightness == Brightness.dark;
        final surfaceColor = theme.cardTheme.color ?? theme.colorScheme.surface;
        // Carte compacte 64dp selon specs Android/iOS (362x64)
        // Style distinct pour Annulées : grisé, bordure neutre
        final cardColor = isCancelled
            ? (isDarkTheme ? AppTheme.darkSurfaceContainer : AppTheme.grey100)
            : surfaceColor;
        final borderColor = isCancelled
            ? (isDarkTheme ? AppTheme.darkBorder : AppTheme.grey300)
            : AppTheme.primaryOrange.withOpacity(isDarkTheme ? 0.4 : 0.2);
        final iconColor = isCancelled
            ? (isDarkTheme ? AppTheme.darkTextTertiary : AppTheme.grey500)
            : AppTheme.primaryOrange;
        final titleColor = isCancelled
            ? (isDarkTheme ? AppTheme.darkTextSecondary : AppTheme.grey600)
            : theme.colorScheme.onSurface;
        final subtitleColor = isCancelled
            ? (isDarkTheme ? AppTheme.darkTextTertiary : AppTheme.grey500)
            : theme.colorScheme.onSurfaceVariant;
        final priceColor = isCancelled
            ? (isDarkTheme ? AppTheme.darkTextTertiary : AppTheme.grey500)
            : AppTheme.primaryOrange;

        return Opacity(
          opacity: isCancelled ? 0.85 : 1.0,
          child: Container(
            height: 64,
            margin: const EdgeInsets.only(bottom: 16),
            decoration: BoxDecoration(
              color: cardColor,
              borderRadius: BorderRadius.circular(borderRadius),
              border: Border.all(
                color: borderColor,
                width: ResponsiveHelper.borderWidth(context),
              ),
              boxShadow: isDarkTheme
                  ? null
                  : isCancelled
                  ? ResponsiveHelper.cardShadows(context)
                  : [
                      ...ResponsiveHelper.cardShadows(context),
                      BoxShadow(
                        color: AppTheme.primaryOrange.withOpacity(0.04),
                        blurRadius: 6,
                        offset: const Offset(0, 2),
                      ),
                    ],
            ),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: () =>
                    _showBookingDetailSheet(context, b, statusColor, canCancel),
                borderRadius: BorderRadius.circular(borderRadius),
                child: Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: padding,
                    vertical: 8,
                  ),
                  child: Row(
                    children: [
                      // Icône véhicule 40x40
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: isCancelled
                              ? (isDarkTheme
                                    ? AppTheme.darkBorder
                                    : AppTheme.grey200)
                              : (isDarkTheme
                                    ? AppTheme.darkSurfaceContainer
                                    : AppTheme.grey50),
                          borderRadius: BorderRadius.circular(
                            borderRadius * 0.6,
                          ),
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(
                            borderRadius * 0.6,
                          ),
                          child: DrebaVehicleImage(
                            serviceType: b.serviceType ?? b.taxiCategory,
                            fit: BoxFit.contain,
                            fallbackIconSize: 20,
                            fallbackColor: iconColor,
                          ),
                        ),
                      ),
                      SizedBox(width: padding * 0.8),
                      // Infos course + adresse
                      Expanded(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    RideLabelHelper.rideNameFromBooking(b),
                                    style: GoogleFonts.poppins(
                                      fontSize: bodySize * 0.95,
                                      fontWeight: FontWeight.w700,
                                      color: titleColor,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppTheme.accentGold.withOpacity(
                                      0.14,
                                    ),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    _rideModeLabel(b.rideMode),
                                    style: GoogleFonts.poppins(
                                      fontSize: 9.5,
                                      fontWeight: FontWeight.w700,
                                      color: AppTheme.accentGold,
                                    ),
                                  ),
                                ),
                                if (b.isPaidForSomeoneElse == true &&
                                    (b.passengerName ?? '').isNotEmpty) ...[
                                  const SizedBox(width: 6),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 5,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppTheme.primaryOrange.withOpacity(
                                        0.15,
                                      ),
                                      borderRadius: BorderRadius.circular(4),
                                      border: Border.all(
                                        color: AppTheme.primaryOrange
                                            .withOpacity(0.3),
                                        width: 1,
                                      ),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          Icons.card_giftcard,
                                          size: 10,
                                          color: AppTheme.primaryOrange,
                                        ),
                                        const SizedBox(width: 3),
                                        Text(
                                          'Pour quelqu\'un',
                                          style: GoogleFonts.poppins(
                                            fontSize: 9,
                                            fontWeight: FontWeight.w600,
                                            color: AppTheme.primaryOrange,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ],
                            ),
                            const SizedBox(height: 2),
                            Text(
                              b.pickupAddress,
                              style: GoogleFonts.poppins(
                                fontSize: bodySize * 0.75,
                                color: subtitleColor,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                      // Statut + Prix
                      Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: statusColor.withOpacity(0.15),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              _getStatusLabel(b.status),
                              style: GoogleFonts.poppins(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                color: statusColor,
                                letterSpacing: 0.3,
                              ),
                            ),
                          ),
                          if (b.estimatedPrice != null) ...[
                            const SizedBox(height: 4),
                            Text(
                              '${b.estimatedPrice!.toStringAsFixed(0)} F',
                              style: GoogleFonts.poppins(
                                fontSize: bodySize * 0.9,
                                fontWeight: FontWeight.w700,
                                color: priceColor,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  String _getStatusLabel(String status) {
    switch (status.toLowerCase()) {
      case 'pending':
        return 'Attente';
      case 'accepted':
        return 'Acceptée';
      case 'in_progress':
        return 'En cours';
      case 'completed':
        return 'Terminée';
      case 'cancelled':
        return 'Annulée';
      default:
        return status.toUpperCase();
    }
  }

  String _rideModeLabel(String? mode) {
    return 'Mode seul';
  }

  String _getEmptyHistoryMessage(String filter) {
    switch (filter) {
      case 'cancelled':
        return 'Aucune réservation annulée';
      case 'completed':
        return 'Aucune course terminée';
      case 'pending':
        return 'Aucune course en attente';
      case 'accepted':
        return 'Aucune course acceptée';
      case 'in_progress':
        return 'Aucune course en cours';
      default:
        return 'Aucune réservation';
    }
  }

  String _formatDateTime(DateTime? dt) {
    if (dt == null) return '—';
    try {
      return DateFormat('dd/MM/yyyy HH:mm', 'fr').format(dt);
    } catch (_) {
      return DateFormat('dd/MM/yyyy HH:mm').format(dt);
    }
  }

  String _formatPaymentMethod(String? method) {
    switch (method) {
      case 'wallet':
        return 'Portefeuille';
      case 'nita':
        return 'NITA';
      case 'amana':
        return 'AMANA';
      case 'cash':
        return 'Espèces';
      default:
        return method ?? '—';
    }
  }

  void _showBookingDetailSheet(
    BuildContext context,
    Booking b,
    Color statusColor,
    bool canCancel,
  ) {
    final padding = ResponsiveHelper.spacing(context);
    final bodySize = ResponsiveHelper.bodyFontSize(context);
    final borderRadius = ResponsiveHelper.borderRadius(context);
    final displayDate = _formatDateTime(
      b.scheduledDateTime ?? b.createdAt ?? b.updatedAt,
    );

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) {
        final theme = Theme.of(ctx);
        return Container(
          decoration: BoxDecoration(
            color: theme.colorScheme.surface,
            borderRadius: BorderRadius.vertical(
              top: Radius.circular(borderRadius * 1.5),
            ),
          ),
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(ctx).padding.bottom + 16,
          ),
          child: SingleChildScrollView(
            padding: EdgeInsets.all(padding * 1.2),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 16),
                    decoration: BoxDecoration(
                      color: theme.dividerColor,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                Row(
                  children: [
                    Container(
                      width: 56,
                      height: 56,
                      decoration: BoxDecoration(
                        color: AppTheme.grey50,
                        borderRadius: BorderRadius.circular(borderRadius * 0.8),
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(borderRadius * 0.8),
                        child: DrebaVehicleImage(
                          serviceType: b.serviceType ?? b.taxiCategory,
                          fit: BoxFit.contain,
                          fallbackColor: AppTheme.primaryOrange,
                        ),
                      ),
                    ),
                    SizedBox(width: padding),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            RideLabelHelper.rideNameFromBooking(b),
                            style: GoogleFonts.poppins(
                              fontSize: bodySize * 1.1,
                              fontWeight: FontWeight.w700,
                              color: Theme.of(context).colorScheme.onSurface,
                            ),
                          ),
                          if (b.taxiCategory != null)
                            Text(
                              b.taxiCategory == 'simple'
                                  ? 'Taxi Simple'
                                  : b.taxiCategory == 'standard'
                                  ? 'Taxi Standard'
                                  : 'Taxi VIP',
                              style: GoogleFonts.poppins(
                                fontSize: bodySize * 0.85,
                                color: AppTheme.grey600,
                              ),
                            ),
                          Text(
                            _rideModeLabel(b.rideMode),
                            style: GoogleFonts.poppins(
                              fontSize: bodySize * 0.82,
                              fontWeight: FontWeight.w600,
                              color: AppTheme.accentGold,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: EdgeInsets.symmetric(
                        horizontal: padding * 0.8,
                        vertical: padding * 0.4,
                      ),
                      decoration: BoxDecoration(
                        color: statusColor.withOpacity(0.15),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: statusColor.withOpacity(0.3),
                          width: 1,
                        ),
                      ),
                      child: Text(
                        _getStatusLabel(b.status),
                        style: GoogleFonts.poppins(
                          fontSize: bodySize * 0.85,
                          fontWeight: FontWeight.w700,
                          color: statusColor,
                        ),
                      ),
                    ),
                  ],
                ),
                if (b.estimatedPrice != null) ...[
                  SizedBox(height: padding),
                  Container(
                    padding: EdgeInsets.symmetric(
                      horizontal: padding,
                      vertical: padding * 0.6,
                    ),
                    decoration: BoxDecoration(
                      color: AppTheme.primaryOrange.withOpacity(0.15),
                      borderRadius: BorderRadius.circular(borderRadius * 0.6),
                    ),
                    child: Text(
                      '${b.estimatedPrice!.toStringAsFixed(0)} FCFA',
                      style: GoogleFonts.poppins(
                        fontSize: bodySize * 1.2,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.primaryOrange,
                      ),
                    ),
                  ),
                ],
                SizedBox(height: padding * 0.8),
                _buildDetailRow(
                  ctx,
                  Icons.schedule,
                  'Date: $displayDate',
                  AppTheme.grey600,
                ),
                SizedBox(height: padding),
                _buildDetailRow(
                  ctx,
                  Icons.location_on,
                  b.pickupAddress,
                  AppTheme.primaryOrange,
                ),
                if ((b.destinationAddress ?? '').isNotEmpty)
                  _buildDetailRow(
                    ctx,
                    Icons.place,
                    b.destinationAddress!,
                    AppTheme.accentOrange,
                  ),
                if (b.stops != null && b.stops!.isNotEmpty) ...[
                  SizedBox(height: padding * 0.6),
                  Text(
                    'Arrêts',
                    style: GoogleFonts.poppins(
                      fontSize: bodySize * 0.95,
                      fontWeight: FontWeight.w600,
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 6),
                  ...b.stops!.asMap().entries.map((entry) {
                    final index = entry.key + 1;
                    final stop = entry.value;
                    final address = (stop['address'] ?? '').toString().trim();
                    return _buildDetailRow(
                      ctx,
                      Icons.flag,
                      address.isEmpty
                          ? 'Arrêt $index'
                          : 'Arrêt $index: $address',
                      AppTheme.grey600,
                    );
                  }),
                ],
                if (b.paymentMethod != null)
                  _buildDetailRow(
                    ctx,
                    Icons.payments_outlined,
                    'Paiement: ${_formatPaymentMethod(b.paymentMethod)}',
                    AppTheme.grey600,
                  ),
                if (b.paymentTiming != null)
                  _buildDetailRow(
                    ctx,
                    Icons.timer_outlined,
                    b.paymentTiming == 'now'
                        ? 'Paiement immédiat'
                        : 'Paiement après course',
                    AppTheme.grey600,
                  ),
                if ((b.passengerName ?? '').isNotEmpty ||
                    (b.passengerPhone ?? '').isNotEmpty)
                  _buildDetailRow(
                    ctx,
                    Icons.person_outline,
                    'Passager: ${(b.passengerName ?? '').isNotEmpty ? b.passengerName : '—'}'
                    '${(b.passengerPhone ?? '').isNotEmpty ? ' • ${b.passengerPhone}' : ''}',
                    AppTheme.grey600,
                  ),
                if ((b.payerName ?? '').isNotEmpty ||
                    (b.payerPhone ?? '').isNotEmpty)
                  _buildDetailRow(
                    ctx,
                    Icons.account_circle_outlined,
                    'Payeur: ${(b.payerName ?? '').isNotEmpty ? b.payerName : '—'}'
                    '${(b.payerPhone ?? '').isNotEmpty ? ' • ${b.payerPhone}' : ''}',
                    AppTheme.grey600,
                  ),
                SizedBox(height: padding * 0.8),
                Text(
                  'Chauffeur & véhicule',
                  style: GoogleFonts.poppins(
                    fontSize: bodySize * 0.95,
                    fontWeight: FontWeight.w600,
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                ),
                const SizedBox(height: 6),
                if (b.driverId == null)
                  Text(
                    'Les informations seront visibles après acceptation de la course.',
                    style: GoogleFonts.poppins(
                      fontSize: bodySize * 0.85,
                      color: AppTheme.grey600,
                    ),
                  )
                else
                  FutureBuilder<Driver?>(
                    future: _firestore.getDriver(b.driverId!),
                    builder: (context, driverSnap) {
                      final driver = driverSnap.data;
                      final driverName =
                          driver?.fullName ?? b.driverName ?? 'Chauffeur';
                      final driverPhone = driver?.phone ?? b.driverPhone ?? '';
                      final vehicleBrand = driver?.vehicleBrand;
                      final vehicleColor = driver?.vehicleColor;
                      final vehiclePlate = driver?.plate;
                      final serviceType =
                          driver?.serviceType ??
                          b.serviceType ??
                          b.taxiCategory;
                      final vehicleParts = <String>[];
                      if ((vehicleBrand ?? '').isNotEmpty) {
                        vehicleParts.add(vehicleBrand!);
                      }
                      if ((vehicleColor ?? '').isNotEmpty) {
                        vehicleParts.add(vehicleColor!);
                      }
                      if ((vehiclePlate ?? '').isNotEmpty) {
                        vehicleParts.add('Plaque $vehiclePlate');
                      }
                      final vehicleText = vehicleParts.join(' • ');

                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _buildDetailRow(
                            ctx,
                            Icons.person,
                            driverPhone.isNotEmpty
                                ? '$driverName • $driverPhone'
                                : driverName,
                            AppTheme.grey600,
                          ),
                          if (serviceType != null && serviceType.isNotEmpty)
                            _buildDetailRow(
                              ctx,
                              Icons.local_taxi,
                              'Service: ${serviceType.toUpperCase()}',
                              AppTheme.grey600,
                            ),
                          _buildDetailRow(
                            ctx,
                            Icons.people_alt_outlined,
                            'Mode: ${_rideModeLabel(b.rideMode)}',
                            AppTheme.grey600,
                          ),
                          if (vehicleText.isNotEmpty)
                            _buildDetailRow(
                              ctx,
                              Icons.directions_car,
                              vehicleText,
                              AppTheme.grey600,
                            ),
                        ],
                      );
                    },
                  ),
                if (b.status == 'cancelled' &&
                    (b.cancelReason != null ||
                        b.cancelReasonCustom != null)) ...[
                  SizedBox(height: padding * 0.8),
                  _buildDetailRow(
                    ctx,
                    Icons.cancel_outlined,
                    'Raison: ${b.cancelReason ?? ''}${b.cancelReasonCustom != null && b.cancelReasonCustom!.isNotEmpty ? (b.cancelReason != null && b.cancelReason!.isNotEmpty ? ' - ' : '') + b.cancelReasonCustom! : ''}',
                    AppTheme.grey600,
                  ),
                ],
                SizedBox(height: padding * 1.2),
                Wrap(
                  spacing: padding,
                  runSpacing: padding * 0.8,
                  children: [
                    if (b.bookingId != null &&
                        b.status != 'completed' &&
                        b.status != 'cancelled')
                      OutlinedButton.icon(
                        onPressed: () {
                          Navigator.pop(ctx);
                          if (b.status == 'accepted' ||
                              b.status == 'in_progress') {
                            final route =
                                BookingNavigationHelper.clientRouteForBooking(
                                  b,
                                );
                            if (route != null) context.push(route);
                          } else if (b.status == 'pending') {
                            context.push('/driver-selection/${b.bookingId}');
                          } else {
                            context.push('/driver-selection/${b.bookingId}');
                          }
                        },
                        icon: const Icon(Icons.map, size: 18),
                        label: Text(
                          (b.status == 'accepted' || b.status == 'in_progress')
                              ? 'Suivre la course'
                              : 'Suivre',
                        ),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppTheme.primaryOrange,
                          side: const BorderSide(color: AppTheme.primaryOrange),
                        ),
                      ),
                    if (b.status == 'completed')
                      OutlinedButton.icon(
                        onPressed: () {
                          Navigator.pop(ctx);
                          _downloadBookingReceipt(b);
                        },
                        icon: const Icon(Icons.receipt_long, size: 18),
                        label: const Text('Télécharger le reçu'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppTheme.primaryOrange,
                          side: const BorderSide(color: AppTheme.primaryOrange),
                        ),
                      ),
                    if (b.status == 'completed' || b.status == 'cancelled')
                      OutlinedButton.icon(
                        onPressed: () {
                          Navigator.pop(ctx);
                          _rebookFromHistory(b);
                        },
                        icon: const Icon(Icons.replay, size: 18),
                        label: const Text('Recommander'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppTheme.primaryGreen,
                          side: const BorderSide(color: AppTheme.primaryGreen),
                        ),
                      ),
                    if (b.status == 'completed' || b.status == 'cancelled')
                      OutlinedButton.icon(
                        onPressed: () {
                          Navigator.pop(ctx);
                          LostItemsPage.showReportSheet(context, booking: b);
                        },
                        icon: const Icon(Icons.inventory_2_outlined, size: 18),
                        label: const Text('Signaler objet perdu'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppTheme.accentGold,
                          side: const BorderSide(color: AppTheme.accentGold),
                        ),
                      ),
                    if (b.status == 'accepted' || b.status == 'in_progress')
                      OutlinedButton.icon(
                        onPressed: () {
                          Navigator.pop(ctx);
                          LostItemsPage.showReportSheet(context, booking: b);
                        },
                        icon: const Icon(Icons.inventory_2_outlined, size: 18),
                        label: const Text('Objet perdu'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppTheme.accentGold,
                          side: const BorderSide(color: AppTheme.accentGold),
                        ),
                      ),
                    if (canCancel && b.bookingId != null)
                      OutlinedButton.icon(
                        onPressed: () {
                          Navigator.pop(ctx);
                          _cancelBooking(b);
                        },
                        icon: const Icon(Icons.cancel, size: 18),
                        label: const Text('Annuler'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppTheme.errorRed,
                          side: const BorderSide(color: AppTheme.errorRed),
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

  Future<void> _downloadBookingReceipt(Booking b) async {
    final bookingId = b.bookingId;
    if (bookingId == null || bookingId.isEmpty) return;
    try {
      final invoice = await _firestore.getRideInvoiceByBookingId(bookingId);
      if (!mounted) return;
      if (invoice == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Reçu indisponible pour cette course.')),
        );
        return;
      }
      String? driverName = b.driverName;
      if ((driverName == null || driverName.isEmpty) && b.driverId != null) {
        final driver = await _firestore.getDriver(b.driverId!);
        driverName = driver?.fullName;
      }
      await RideReceiptExport.exportPdf(
        invoice: invoice,
        pickupAddress: b.pickupAddress,
        destinationAddress: b.destinationAddress ?? '—',
        driverName: driverName,
        clientName: b.clientName,
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Impossible de générer le reçu : $e')),
      );
    }
  }

  Widget _buildDetailRow(
    BuildContext context,
    IconData icon,
    String text,
    Color color,
  ) {
    final padding = ResponsiveHelper.spacing(context);
    final bodySize = ResponsiveHelper.bodyFontSize(context);
    final onSurface = Theme.of(context).colorScheme.onSurface;
    return Padding(
      padding: EdgeInsets.only(bottom: padding * 0.6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: color),
          SizedBox(width: padding * 0.8),
          Expanded(
            child: Text(
              text,
              style: GoogleFonts.poppins(
                fontSize: bodySize,
                fontWeight: FontWeight.w500,
                color: onSurface,
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _showMenu(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final theme = Theme.of(ctx);
        final onSurface = theme.colorScheme.onSurface;
        final isDark = theme.brightness == Brightness.dark;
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
                    'Mon Compte',
                    style: GoogleFonts.poppins(
                      color: onSurface,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  onTap: () async {
                    HapticFeedbackHelper.selection();
                    Navigator.pop(ctx);
                    await _openClientProfile();
                  },
                ),
                ListTile(
                  leading: Icon(Icons.favorite, color: AppTheme.primaryGreen),
                  title: Text(
                    'Mes favoris',
                    style: GoogleFonts.poppins(
                      color: onSurface,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  subtitle: Text(
                    'Lieux enregistrés et suggestions intelligentes',
                    style: GoogleFonts.poppins(
                      fontSize: 12,
                      color: isDark
                          ? AppTheme.darkTextSecondary
                          : AppTheme.grey600,
                    ),
                  ),
                  onTap: () {
                    HapticFeedbackHelper.selection();
                    Navigator.pop(ctx);
                    context.push('/favorites');
                  },
                ),
                ListTile(
                  leading: Icon(Icons.grid_view_outlined, color: onSurface),
                  title: Text(
                    'Services',
                    style: GoogleFonts.poppins(
                      color: onSurface,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  onTap: () {
                    HapticFeedbackHelper.selection();
                    Navigator.pop(ctx);
                    context.push('/services');
                  },
                ),
                ListTile(
                  leading: Icon(Icons.settings_outlined, color: onSurface),
                  title: Text(
                    'Paramètres',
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
              ],
            ),
          ),
        );
      },
    );
  }

  void _showNotifications(BuildContext context) {
    final clientPhone = _clientPhoneE164;
    if (clientPhone == null || clientPhone.isEmpty) return;

    final normalizedPhone = clientPhone.replaceAll(RegExp(r'\s'), '');

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (context) {
        final theme = Theme.of(context);
        return Container(
          height: MediaQuery.of(context).size.height * 0.6,
          decoration: BoxDecoration(
            color: theme.colorScheme.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                margin: const EdgeInsets.only(top: 12, bottom: 8),
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: theme.dividerColor,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(20),
                child: Row(
                  children: [
                    Text(
                      'Notifications',
                      style: GoogleFonts.poppins(
                        fontSize: ResponsiveHelper.titleFontSize(context),
                        fontWeight: FontWeight.w700,
                        color: theme.colorScheme.onSurface,
                      ),
                    ),
                  ],
                ),
              ),
              const Divider(),
              Expanded(
                child: StreamBuilder<List<Map<String, dynamic>>>(
                  stream: _firestore.watchClientNotifications(normalizedPhone),
                  builder: (context, snapshot) {
                    if (snapshot.connectionState == ConnectionState.waiting) {
                      return const Center(
                        child: CircularProgressIndicator(
                          color: AppTheme.accentGold,
                        ),
                      );
                    }
                    final notifications = snapshot.data ?? [];
                    if (notifications.isEmpty) {
                      final emptyTheme = Theme.of(context);
                      return Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.notifications_none,
                              size: 64,
                              color: emptyTheme.colorScheme.onSurfaceVariant,
                            ),
                            const SizedBox(height: 16),
                            Text(
                              'Aucune notification',
                              style: GoogleFonts.poppins(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                                color: emptyTheme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'Vous serez notifié ici de vos réservations.',
                              textAlign: TextAlign.center,
                              style: GoogleFonts.poppins(
                                fontSize: 14,
                                color: AppTheme.grey500,
                              ),
                            ),
                          ],
                        ),
                      );
                    }
                    return ListView.builder(
                      padding: const EdgeInsets.all(20),
                      itemCount: notifications.length,
                      itemBuilder: (context, index) {
                        final n = notifications[index];
                        final title = n['title'] as String? ?? 'Notification';
                        final message = n['message'] as String? ?? '';
                        final isRead = n['isRead'] as bool? ?? false;
                        final createdAt = n['createdAt'] as DateTime?;
                        final bookingId = n['bookingId'] as String?;
                        final time = createdAt != null
                            ? _formatNotificationTime(createdAt)
                            : '';
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: InkWell(
                            onTap: () async {
                              HapticFeedbackHelper.light();
                              Navigator.pop(context);
                              if (!isRead && n['id'] != null) {
                                _firestore.markClientNotificationRead(
                                  normalizedPhone,
                                  n['id'] as String,
                                );
                              }
                              if (bookingId != null && mounted) {
                                final booking = await _firestore.getBooking(
                                  bookingId,
                                );
                                if (booking != null) {
                                  if (booking.status == 'accepted' ||
                                      booking.status == 'in_progress') {
                                    final route =
                                        BookingNavigationHelper.clientRouteForBooking(
                                          booking,
                                        );
                                    if (route != null) context.push(route);
                                  } else {
                                    _onTabTap(0);
                                  }
                                }
                              }
                            },
                            borderRadius: BorderRadius.circular(12),
                            child: _buildNotificationItem(
                              context,
                              title: title,
                              message: message,
                              time: time,
                              isRead: isRead,
                            ),
                          ),
                        );
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  String _formatNotificationTime(DateTime dt) {
    final now = DateTime.now();
    final diff = now.difference(dt);
    if (diff.inMinutes < 1) return 'À l\'instant';
    if (diff.inMinutes < 60) return 'Il y a ${diff.inMinutes} min';
    if (diff.inHours < 24) return 'Il y a ${diff.inHours} h';
    if (diff.inDays < 7) return 'Il y a ${diff.inDays} j';
    return DateFormat('dd/MM').format(dt);
  }

  Widget _buildNotificationItem(
    BuildContext context, {
    required String title,
    required String message,
    required String time,
    required bool isRead,
  }) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final surfaceColor = theme.colorScheme.surface;
    final borderColor = isRead
        ? (isDark ? AppTheme.darkBorder : AppTheme.grey200)
        : AppTheme.accentGold.withOpacity(isDark ? 0.4 : 0.3);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isRead ? surfaceColor : AppTheme.accentGold.withOpacity(0.05),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor, width: 1),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: AppTheme.accentGold.withOpacity(0.1),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.notifications,
              color: AppTheme.accentGold,
              size: 20,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: GoogleFonts.poppins(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: theme.colorScheme.onSurface,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  message,
                  style: GoogleFonts.poppins(
                    fontSize: 13,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  time,
                  style: GoogleFonts.poppins(
                    fontSize: 11,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          if (!isRead)
            Container(
              width: 8,
              height: 8,
              decoration: const BoxDecoration(
                color: AppTheme.accentGold,
                shape: BoxShape.circle,
              ),
            ),
        ],
      ),
    );
  }

  // Carte course active (acceptée/en cours) ou en attente
  Widget _buildActiveBookingCard(List<Booking> bookings) {
    final activeBookings =
        bookings
            .where(
              (b) =>
                  b.status == 'accepted' ||
                  b.status == 'in_progress' ||
                  b.status == 'pending',
            )
            .toList()
          ..sort((a, b) {
            // Priorité : accepted/in_progress avant pending
            final aPri = (a.status == 'accepted' || a.status == 'in_progress')
                ? 0
                : 1;
            final bPri = (b.status == 'accepted' || b.status == 'in_progress')
                ? 0
                : 1;
            return aPri.compareTo(bPri);
          });

    if (activeBookings.isEmpty) {
      return const SizedBox.shrink(); // Ne rien afficher si pas de course active
    }

    final activeBooking = activeBookings.first;
    final isPending = activeBooking.status == 'pending';
    return LayoutBuilder(
      builder: (context, _) {
        final padding = ResponsiveHelper.spacing(context);
        final borderRadius = ResponsiveHelper.borderRadius(context);
        final bodySize = ResponsiveHelper.bodyFontSize(context);

        return Container(
          margin: EdgeInsets.only(bottom: padding),
          padding: EdgeInsets.all(padding * 1.2),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [
                AppTheme.primaryGreen.withOpacity(0.15),
                AppTheme.primaryGreen.withOpacity(0.08),
              ],
            ),
            borderRadius: BorderRadius.circular(borderRadius * 1.2),
            border: Border.all(
              color: AppTheme.primaryGreen.withOpacity(0.4),
              width: 2,
            ),
            boxShadow: [
              BoxShadow(
                color: AppTheme.primaryGreen.withOpacity(0.2),
                blurRadius: 10,
                spreadRadius: 1,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: EdgeInsets.all(padding * 0.6),
                    decoration: BoxDecoration(
                      color: AppTheme.primaryGreen,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.directions_car,
                      color: Colors.white,
                      size: ResponsiveHelper.iconSize(
                        context,
                        small: 20,
                        medium: 24,
                        large: 28,
                      ),
                    ),
                  ),
                  SizedBox(width: padding),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          isPending ? 'Course en attente' : 'Course en cours',
                          style: GoogleFonts.poppins(
                            fontSize: bodySize * 1.1,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.primaryGreen,
                          ),
                        ),
                        if (activeBooking.pickupAddress.isNotEmpty) ...[
                          SizedBox(height: padding * 0.3),
                          Text(
                            activeBooking.pickupAddress,
                            style: GoogleFonts.poppins(
                              fontSize: bodySize * 0.9,
                              color: AppTheme.grey600,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (activeBooking.bookingId != null) ...[
                    ElevatedButton.icon(
                      onPressed: () {
                        if (isPending) {
                          context.push(
                            '/driver-selection/${activeBooking.bookingId}',
                          );
                          return;
                        }
                        final route =
                            BookingNavigationHelper.clientRouteForBooking(
                              activeBooking,
                            );
                        if (route != null) context.push(route);
                      },
                      icon: Icon(
                        isPending ? Icons.hourglass_empty : Icons.map,
                        size: ResponsiveHelper.iconSize(
                          context,
                          small: 16,
                          medium: 18,
                          large: 20,
                        ),
                      ),
                      label: Text(
                        isPending ? 'Continuer l\'attente' : 'Suivre',
                        style: GoogleFonts.poppins(
                          fontSize: bodySize * 0.9,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.primaryGreen,
                        foregroundColor: Colors.white,
                        padding: EdgeInsets.symmetric(
                          horizontal: padding * 1.2,
                          vertical: padding * 0.8,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(
                            borderRadius * 0.8,
                          ),
                        ),
                      ),
                    ),
                    if (isPending || activeBooking.status == 'accepted')
                      Padding(
                        padding: EdgeInsets.only(left: padding * 0.6),
                        child: IconButton(
                          onPressed: () => _cancelBooking(activeBooking),
                          icon: Icon(
                            Icons.cancel_outlined,
                            size: ResponsiveHelper.iconSize(
                              context,
                              small: 20,
                              medium: 22,
                              large: 24,
                            ),
                            color: AppTheme.errorRed,
                          ),
                          tooltip: 'Annuler la course',
                          style: IconButton.styleFrom(
                            padding: EdgeInsets.all(padding * 0.5),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                        ),
                      ),
                  ],
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  // Onglet Historique (réservations) - Même structure que chauffeur : stats, regroupement par date, bouton Signaler un objet perdu dans le détail
  Widget _buildBookingsTab(List<Booking> bookings) {
    final historyBookings = bookings.where((b) => b.driverId != null).toList();
    final activeBookings = bookings
        .where(
          (b) =>
              b.status == 'pending' ||
              b.status == 'accepted' ||
              b.status == 'in_progress',
        )
        .toList();
    final List<Booking> filteredBookings = historyBookings.where((b) {
      if (_bookingFilter == 'all') return true;
      return b.status == _bookingFilter;
    }).toList();

    final completed = filteredBookings
        .where((b) => b.status == 'completed')
        .toList();
    final cancelled = filteredBookings
        .where((b) => b.status == 'cancelled')
        .toList();

    final Map<String, List<Booking>> groupedByDate = {};
    for (final b in filteredBookings) {
      final date = b.updatedAt ?? b.createdAt ?? DateTime.now();
      final dateKey = DateFormat('yyyy-MM-dd').format(date);
      groupedByDate.putIfAbsent(dateKey, () => []).add(b);
    }
    final sortedDates = groupedByDate.keys.toList()
      ..sort((a, b) => b.compareTo(a));

    String dateLabel(String dateKey) {
      final date = DateTime.parse(dateKey);
      final now = DateTime.now();
      final todayKey = DateFormat('yyyy-MM-dd').format(now);
      final yesterdayKey = DateFormat(
        'yyyy-MM-dd',
      ).format(now.subtract(const Duration(days: 1)));
      if (dateKey == todayKey) return 'Aujourd\'hui';
      if (dateKey == yesterdayKey) return 'Hier';
      try {
        final s = DateFormat('EEEE d MMMM yyyy', 'fr_FR').format(date);
        return s[0].toUpperCase() + s.substring(1);
      } catch (_) {
        return DateFormat('d/MM/yyyy').format(date);
      }
    }

    return RefreshIndicator(
      onRefresh: () async {
        await Future.delayed(const Duration(milliseconds: 500));
      },
      color: AppTheme.primaryGreen,
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        key: const PageStorageKey<String>('bookings_tab_scroll'),
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(15, 16, 15, 0),
            sliver: SliverList(
              delegate: SliverChildListDelegate([
                if (activeBookings.isNotEmpty) ...[
                  _buildActiveBookingCard(activeBookings),
                  const SizedBox(height: 16),
                ],
                if (_clientPhoneE164 != null &&
                    _clientPhoneE164!.trim().isNotEmpty)
                  _buildBusBookingsSection(),
                if (_clientPhoneE164 != null &&
                    _clientPhoneE164!.trim().isNotEmpty)
                  const SizedBox(height: 16),
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Historique',
                          style: GoogleFonts.poppins(
                            fontSize: 24,
                            fontWeight: FontWeight.w700,
                            color: Theme.of(context).colorScheme.onSurface,
                            letterSpacing: -0.5,
                          ),
                        ),
                      ),
                      TextButton.icon(
                        onPressed: () => LostItemsPage.showReportSheet(context),
                        icon: const Icon(Icons.inventory_2_outlined, size: 20),
                        label: const Text('Objet perdu'),
                        style: TextButton.styleFrom(
                          foregroundColor: AppTheme.primaryOrange,
                        ),
                      ),
                    ],
                  ),
                ),
                _buildBookingFilters(),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: _buildHistoryStatCard(
                        'Total',
                        '${filteredBookings.length}',
                        Icons.receipt_long,
                        AppTheme.accentGold,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _buildHistoryStatCard(
                        'Terminées',
                        '${completed.length}',
                        Icons.check_circle,
                        AppTheme.primaryGreen,
                      ),
                    ),
                    const SizedBox(width: 12),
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
                const SizedBox(height: 16),
              ]),
            ),
          ),
          if (filteredBookings.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(32),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        _bookingFilter == 'cancelled'
                            ? Icons.cancel_outlined
                            : Icons.history,
                        size: 48,
                        color: AppTheme.grey400,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        _getEmptyHistoryMessage(_bookingFilter),
                        style: GoogleFonts.poppins(
                          fontSize: 16,
                          color: AppTheme.grey500,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                ),
              ),
            )
          else
            ...sortedDates.map((dateKey) {
              final dateBookings = groupedByDate[dateKey]!;
              final isCollapsed = _collapsedHistoryDateKeys.contains(dateKey);
              return SliverMainAxisGroup(
                slivers: [
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(15, 20, 15, 12),
                      child: Material(
                        color: Colors.transparent,
                        child: InkWell(
                          borderRadius: BorderRadius.circular(10),
                          onTap: () {
                            HapticFeedbackHelper.selection();
                            setState(() {
                              if (isCollapsed) {
                                _collapsedHistoryDateKeys.remove(dateKey);
                              } else {
                                _collapsedHistoryDateKeys.add(dateKey);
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
                                    dateLabel(dateKey),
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
                                    color: Theme.of(context)
                                        .colorScheme
                                        .surfaceContainerHighest
                                        .withOpacity(0.6),
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Text(
                                    '${dateBookings.length}',
                                    style: GoogleFonts.poppins(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: Theme.of(
                                        context,
                                      ).colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Icon(
                                  isCollapsed
                                      ? Icons.keyboard_arrow_down_rounded
                                      : Icons.keyboard_arrow_up_rounded,
                                  size: 20,
                                  color: Theme.of(
                                    context,
                                  ).colorScheme.onSurfaceVariant,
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
                      padding: const EdgeInsets.fromLTRB(15, 0, 15, 16),
                      sliver: SliverList(
                        delegate: SliverChildBuilderDelegate((context, index) {
                          final booking = dateBookings[index];
                          return RepaintBoundary(
                            key: ValueKey(
                              'booking_${booking.bookingId ?? index}_$index',
                            ),
                            child:
                                _bookingCard(
                                  booking,
                                  displayIndex: index + 1,
                                ).animate().fadeIn(
                                  duration: 180.ms,
                                  delay: (index * 28).ms,
                                ),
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

  Widget _buildBusBookingsSection() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final phone = _clientPhoneE164 ?? '';
    if (phone.isEmpty) return const SizedBox.shrink();
    return StreamBuilder<List<Map<String, dynamic>>>(
      stream: _firestore.watchClientBusBookings(phone),
      builder: (context, snap) {
        final list = snap.data ?? [];
        if (list.isEmpty) return const SizedBox.shrink();
        final pending = list
            .where((b) => (b['status'] ?? 'pending') == 'pending')
            .length;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Row(
                children: [
                  Icon(
                    Icons.directions_bus,
                    size: 22,
                    color: isDark
                        ? AppTheme.darkAccentYellow
                        : AppTheme.accentGold,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'Réservations bus',
                    style: GoogleFonts.poppins(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
                  ),
                ],
              ),
            ),
            Row(
              children: [
                Expanded(
                  child: _buildHistoryStatCard(
                    'Total',
                    '${list.length}',
                    Icons.receipt_long,
                    AppTheme.accentGold,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _buildHistoryStatCard(
                    'En attente',
                    '$pending',
                    Icons.schedule,
                    AppTheme.primaryGreen,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            ...list.take(5).map((b) {
              final createdAt = b['createdAt'];
              DateTime? date;
              if (createdAt != null) {
                if (createdAt is DateTime) date = createdAt;
                if (createdAt is Timestamp) date = createdAt.toDate();
                if (createdAt is String) date = DateTime.tryParse(createdAt);
              }
              final dateStr = date != null
                  ? DateFormat('d MMM yyyy', 'fr_FR').format(date)
                  : '—';
              final companyName = b['companyName']?.toString() ?? 'Compagnie';
              final departure = b['departure']?.toString() ?? '';
              final destination = b['destination']?.toString() ?? '';
              final status = b['status']?.toString() ?? 'pending';
              return Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: isDark
                      ? AppTheme.darkSurfaceContainer
                      : AppTheme.accentGold.withOpacity(0.08),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: isDark
                        ? AppTheme.darkBorder
                        : AppTheme.accentGold.withOpacity(0.25),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.directions_bus,
                      color: AppTheme.accentGold,
                      size: 28,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            companyName,
                            style: GoogleFonts.poppins(
                              fontWeight: FontWeight.w600,
                              fontSize: 14,
                              color: Theme.of(context).colorScheme.onSurface,
                            ),
                          ),
                          if (departure.isNotEmpty || destination.isNotEmpty)
                            Text(
                              '$departure → $destination',
                              style: GoogleFonts.poppins(
                                fontSize: 12,
                                color: Theme.of(
                                  context,
                                ).colorScheme.onSurfaceVariant,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          Text(
                            dateStr,
                            style: GoogleFonts.poppins(
                              fontSize: 11,
                              color: AppTheme.grey600,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: status == 'pending'
                            ? AppTheme.primaryGreen.withOpacity(0.15)
                            : Theme.of(context)
                                  .colorScheme
                                  .surfaceContainerHighest
                                  .withOpacity(0.6),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        status == 'pending' ? 'En attente' : status,
                        style: GoogleFonts.poppins(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: status == 'pending'
                              ? AppTheme.primaryGreen
                              : Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
              );
            }),
          ],
        );
      },
    );
  }

  Widget _buildHistoryStatCard(
    String label,
    String value,
    IconData icon,
    Color color,
  ) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withOpacity(isDark ? 0.15 : 0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withOpacity(isDark ? 0.3 : 0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 20, color: color),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  label,
                  style: GoogleFonts.poppins(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            value,
            style: GoogleFonts.poppins(
              fontSize: 20,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBookingFilters() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bgColor = isDark ? AppTheme.darkCard : const Color(0xFFFFFBE7);
    final borderColor = isDark ? AppTheme.darkBorder : const Color(0xFFF3BD06);
    return Container(
      width: double.infinity,
      height: 48,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor, width: isDark ? 1 : 2),
        boxShadow: isDark
            ? null
            : [
                BoxShadow(
                  color: AppTheme.primaryOrange.withOpacity(0.08),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
      ),
      child: Row(
        children: [
          Icon(Icons.filter_list, color: AppTheme.primaryOrange, size: 22),
          const SizedBox(width: 12),
          Expanded(
            child: DropdownButton<String>(
              isExpanded: true,
              value: _bookingFilter,
              underline: const SizedBox(),
              style: GoogleFonts.poppins(
                fontSize: 14,
                color: Theme.of(context).colorScheme.onSurface,
                fontWeight: FontWeight.w500,
              ),
              dropdownColor: bgColor,
              items: const [
                DropdownMenuItem(value: 'all', child: Text('Toutes')),
                DropdownMenuItem(value: 'pending', child: Text('En attente')),
                DropdownMenuItem(value: 'accepted', child: Text('Acceptées')),
                DropdownMenuItem(value: 'in_progress', child: Text('En cours')),
                DropdownMenuItem(value: 'completed', child: Text('Terminées')),
                DropdownMenuItem(value: 'cancelled', child: Text('Annulées')),
              ],
              onChanged: (value) {
                if (value == null) return;
                setState(() => _bookingFilter = value);
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildWalletTab() {
    if (_clientId == null || _clientId!.isEmpty) {
      return Center(
        child: Text(
          'Connectez-vous pour voir votre portefeuille',
          style: GoogleFonts.poppins(color: AppTheme.grey600),
        ),
      );
    }

    final walletStream =
        _walletSnapshotStream ??
        WalletService.watchClientWalletForSession(
          clientId: _clientId,
          phoneE164: _clientPhoneE164,
        );

    return RepaintBoundary(
      child: StreamBuilder<ClientWalletSnapshot>(
        stream: walletStream,
        builder: (context, snapshot) {
          final wallet = snapshot.data ?? const ClientWalletSnapshot();
          final balance = wallet.balance;
          final outstanding = wallet.outstandingAmount;
          final isNegative = balance < 0;
          return SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: ResponsiveHelper.containerPadding(context),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Portefeuille',
                  style: GoogleFonts.poppins(
                    fontSize: ResponsiveHelper.subtitleFontSize(context) * 1.2,
                    fontWeight: FontWeight.w700,
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                ),
                SizedBox(height: ResponsiveHelper.sectionSpacing(context)),
                if (outstanding > 0) ...[
                  OutstandingRegularizationBanner(
                    amountFcfa: outstanding,
                    clientId: _clientId,
                    phoneE164: _clientPhoneE164,
                    onPaid: () {
                      // Rafraîchit le stream portefeuille après paiement.
                      setState(() {});
                    },
                  ),
                  const SizedBox(height: 16),
                ],
                Container(
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: isNegative
                          ? [
                              AppTheme.errorRed,
                              AppTheme.errorRed.withOpacity(0.8),
                            ]
                          : [
                              AppTheme.accentGold,
                              AppTheme.accentGold.withOpacity(0.8),
                            ],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: [
                      BoxShadow(
                        color:
                            (isNegative
                                    ? AppTheme.errorRed
                                    : AppTheme.accentGold)
                                .withOpacity(0.3),
                        blurRadius: 12,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Icon(
                            isNegative
                                ? Icons.warning_amber_rounded
                                : Icons.account_balance_wallet,
                            size: 40,
                            color: Colors.white.withOpacity(0.9),
                          ),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: Image.asset(
                              'assets/icons/icone_logo_dreba.png',
                              height: 32,
                              width: 32,
                              fit: BoxFit.contain,
                              errorBuilder: (_, __, ___) => Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 6,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.white.withOpacity(0.2),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Text(
                                  'DREBA',
                                  style: GoogleFonts.poppins(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 24),
                      Text(
                        isNegative ? 'Solde déficitaire' : 'Solde disponible',
                        style: GoogleFonts.poppins(
                          fontSize: 14,
                          color: Colors.white.withOpacity(0.9),
                        ),
                      ),
                      const SizedBox(height: 4),
                      // Animation légère uniquement sur le montant
                      AnimatedSwitcher(
                        duration: const Duration(milliseconds: 300),
                        transitionBuilder: (child, animation) {
                          return FadeTransition(
                            opacity: animation,
                            child: ScaleTransition(
                              scale: Tween<double>(begin: 0.95, end: 1.0)
                                  .animate(
                                    CurvedAnimation(
                                      parent: animation,
                                      curve: Curves.easeOut,
                                    ),
                                  ),
                              child: child,
                            ),
                          );
                        },
                        child: Text(
                          '${isNegative ? '-' : ''}${balance.abs().toStringAsFixed(0)} FCFA',
                          key: ValueKey(balance),
                          style: GoogleFonts.poppins(
                            fontSize: 28,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),
                Text(
                  'Paiement rapide',
                  style: GoogleFonts.poppins(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  'Utilisez votre portefeuille pour payer vos courses (Wallet, NITA, AMANA).',
                  style: GoogleFonts.poppins(
                    fontSize: 14,
                    color: AppTheme.grey600,
                  ),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: () {
                      HapticFeedbackHelper.light();
                      context.push('/client-wallet-flux');
                    },
                    icon: const Icon(Icons.history, size: 20),
                    label: const Text('Voir l\'historique des transactions'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Theme.of(context).colorScheme.primary,
                      side: BorderSide(
                        color: Theme.of(
                          context,
                        ).colorScheme.primary.withOpacity(0.5),
                      ),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: () => context.push('/client-recharge'),
                    icon: const Icon(Icons.add_circle_outline, size: 20),
                    label: const Text('Recharger mon portefeuille'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.black,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  // Onglet Paramètres
  Widget _buildSettingsTab() {
    return SingleChildScrollView(
      physics:
          const AlwaysScrollableScrollPhysics(), // Permet le scroll même si le contenu est petit
      padding: ResponsiveHelper.containerPadding(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Paramètres',
            style: GoogleFonts.poppins(
              fontSize: ResponsiveHelper.subtitleFontSize(context) * 1.2,
              fontWeight: FontWeight.w700,
              color: Theme.of(context).colorScheme.onSurface,
            ),
          ),
          SizedBox(height: ResponsiveHelper.sectionSpacing(context)),

          // Score du client
          if (_clientPhoneE164 != null)
            Builder(
              builder: (context) {
                final clientId = _clientPhoneE164!
                    .replaceAll('+227', '')
                    .replaceAll(RegExp(r'\D'), '');
                if (clientId.isEmpty) return const SizedBox.shrink();

                return FutureBuilder<double>(
                  future: ClientScoringService().calculateClientScore(clientId),
                  builder: (context, snapshot) {
                    if (snapshot.hasData && snapshot.data != null) {
                      return Padding(
                        padding: EdgeInsets.only(
                          bottom: ResponsiveHelper.sectionSpacing(context),
                        ),
                        child: ScoreBadge(
                          score: snapshot.data!,
                          label: 'Score de fiabilité',
                        ),
                      );
                    }
                    return const SizedBox.shrink();
                  },
                );
              },
            ),

          // Lien vers parrainage
          ListTile(
            leading: Icon(Icons.card_giftcard, color: AppTheme.primaryGreen),
            title: Text(
              'Parrainage',
              style: GoogleFonts.poppins(
                color: Theme.of(context).colorScheme.onSurface,
                fontWeight: FontWeight.w600,
              ),
            ),
            subtitle: Text(
              'Mon code, code parrain, crédits gagnés',
              style: GoogleFonts.poppins(color: AppTheme.grey600),
            ),
            trailing: Icon(Icons.arrow_forward_ios, size: 16),
            onTap: () => context.push('/client-referral'),
          ),
          Divider(),

          // Lien vers modification de profil
          ListTile(
            leading: Icon(Icons.person, color: AppTheme.primaryGreen),
            title: Text(
              'Modifier mon profil',
              style: GoogleFonts.poppins(
                color: Theme.of(context).colorScheme.onSurface,
                fontWeight: FontWeight.w600,
              ),
            ),
            subtitle: Text(
              'Nom, email, téléphone, photo',
              style: GoogleFonts.poppins(color: AppTheme.grey600),
            ),
            trailing: Icon(Icons.arrow_forward_ios, size: 16),
            onTap: () async {
              await context.push('/client-profile-edit');
              if (mounted) _initialLoad();
            },
          ),
          Divider(),

          // Lien vers paramètres généraux
          ListTile(
            leading: Icon(Icons.settings, color: AppTheme.primaryGreen),
            title: Text(
              'Paramètres généraux',
              style: GoogleFonts.poppins(
                color: Theme.of(context).colorScheme.onSurface,
                fontWeight: FontWeight.w600,
              ),
            ),
            subtitle: Text(
              'Notifications, préférences',
              style: GoogleFonts.poppins(color: AppTheme.grey600),
            ),
            trailing: Icon(Icons.arrow_forward_ios, size: 16),
            onTap: () => context.push('/settings'),
          ),
          Divider(),

          // Déconnexion
          ListTile(
            leading: Icon(Icons.logout, color: AppTheme.errorRed),
            title: Text(
              'Déconnexion',
              style: GoogleFonts.poppins(
                color: AppTheme.errorRed,
                fontWeight: FontWeight.w600,
              ),
            ),
            onTap: _logout,
          ),
          const SizedBox(height: 80),
        ],
      ),
    );
  }
}
