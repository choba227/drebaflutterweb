import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show FontFeature;
import 'package:flutter/foundation.dart' show debugPrint, kIsWeb;
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/models/booking_model.dart';
import '../../../../core/utils/booking_navigation_helper.dart';
import '../../../../core/services/firestore_service.dart';
import '../../../../core/services/batch_matching_service.dart'
    show BatchMatchingService, BatchMatchingState, BatchMatchingStatus;
import '../../../../core/services/matching_service.dart' show DriverMatch;
import '../../../../core/services/location_service.dart';
import '../../../../core/services/client_outstanding_service.dart';
import '../../../../core/services/payment_service.dart';
import '../../../../core/services/wallet_service.dart';
import '../../../../core/services/route_service.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/constants/map_bounds.dart';
import '../../../../core/utils/driver_icon_helper.dart';
import '../../../../core/utils/app_navigation_helper.dart';
import '../../../../core/utils/haptic_feedback_helper.dart';
import '../../../../core/utils/booking_publication_draft_store.dart';
import '../../../../core/utils/firestore_error_helper.dart';
import '../../../../core/utils/firestore_payload_helper.dart';
import '../../../../core/utils/responsive_helper.dart';
import '../../../../core/services/app_analytics_service.dart';
import '../../../../core/widgets/common/score_badge.dart';
import '../../../../core/widgets/connectivity_banner.dart';
import '../widgets/booking_search_experience.dart';
import '../../../../core/widgets/modern_map_widget.dart';

double? _locationCoord(dynamic value) {
  if (value == null) return null;
  if (value is num) return value.toDouble();
  if (value is String) return double.tryParse(value);
  return null;
}

/// Page élégante pour la publication de la demande avec batch matching intelligent.
/// Sert aussi de page d'attente (salle d'attente) quand on ouvre avec un [existingBookingId].
/// Intègre toutes les améliorations : scoring, batch matching, matching intelligent, surge pricing
class BookingPublicationPage extends StatefulWidget {
  /// Nouveau booking à publier (flux depuis la réservation).
  final Booking? draftBooking;

  /// Booking déjà publié : on charge et on affiche la salle d'attente / matching.
  final String? existingBookingId;

  /// Si true et que le booking est déjà accepté, redirection vers active-ride.
  final bool autoNav;

  const BookingPublicationPage({
    super.key,
    this.draftBooking,
    this.existingBookingId,
    this.autoNav = false,
  }) : assert(
         draftBooking != null || existingBookingId != null,
         'draftBooking ou existingBookingId requis',
       );

  @override
  State<BookingPublicationPage> createState() => _BookingPublicationPageState();
}

class _BookingPublicationPageState extends State<BookingPublicationPage>
    with TickerProviderStateMixin {
  final FirestoreService _firestoreService = FirestoreService();
  final BatchMatchingService _batchMatchingService = BatchMatchingService();
  final PaymentService _paymentService = PaymentService();

  bool _isPublishing = false;
  bool _isPublished = false;
  bool _isSearching = false;
  String? _error;

  /// True quand l'échec vient du matching (aucun chauffeur / timeout) → afficher bulle « Appeler Dreba ».
  bool _isMatchingFailure = false;
  String? _bookingId;
  String _statusMessage = 'Recherche en cours…';

  /// Booking chargé quand on ouvre avec [existingBookingId].
  Booking? _loadedBooking;

  static const String _drebaPhone = '+22787776776';
  static const int _searchTimeLimitSeconds = 30;

  BatchMatchingState? _currentState;
  StreamSubscription<BatchMatchingState>? _matchingSubscription;
  StreamSubscription<Booking?>? _bookingStatusSubscription;
  bool _navigatedToActiveRide = false;
  bool _isRestartingSearchCycle = false;
  bool _showCallDrebaSuggestion = false;
  int _matchingFailureRetries = 0;
  static const int _maxMatchingFailureRetries = 5;

  late AnimationController _progressController;

  int _elapsedSeconds = 0;
  Timer? _timer;
  Timer? _simulatedTrafficTimer;
  int _simulatedTrafficTick = 0;
  List<LatLng>? _routePoints;
  String? _routeCacheKey;
  bool _showFoundOverlay = false;
  double? _surgeMultiplier;

  @override
  void initState() {
    super.initState();
    DriverIconHelper.preloadMapIcons();
    _startSimulatedTraffic();

    // Animation de progression
    _progressController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 30),
    );

    if (widget.existingBookingId != null) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _loadExistingBooking(),
      );
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) => _publishBooking());
    }
  }

  @override
  void dispose() {
    _matchingSubscription?.cancel();
    _bookingStatusSubscription?.cancel();
    _timer?.cancel();
    _simulatedTrafficTimer?.cancel();
    _progressController.dispose();
    super.dispose();
  }

  void _startSimulatedTraffic() {
    _simulatedTrafficTimer?.cancel();
    _simulatedTrafficTimer = Timer.periodic(const Duration(milliseconds: 900), (
      _,
    ) {
      if (!mounted) return;
      setState(() => _simulatedTrafficTick++);
    });
  }

  void _startBookingStatusWatch(String bookingId) {
    _bookingStatusSubscription?.cancel();
    _bookingStatusSubscription = _firestoreService
        .watchBooking(bookingId)
        .listen((booking) {
          if (!mounted || booking == null || _navigatedToActiveRide) return;
          final surge = booking.surgeMultiplier;
          if (surge != null && surge > 1.0 && surge != _surgeMultiplier) {
            setState(() => _surgeMultiplier = surge);
          }
          final status = booking.status;
          if (status == 'accepted' || status == 'in_progress') {
            _navigatedToActiveRide = true;
            _matchingSubscription?.cancel();
            _timer?.cancel();
            HapticFeedbackHelper.success();
            if (!_showFoundOverlay && mounted) {
              setState(() => _showFoundOverlay = true);
            }
            Future.delayed(const Duration(milliseconds: 1400), () {
              if (!mounted) return;
              final route = BookingNavigationHelper.clientRouteForBooking(
                booking,
              );
              if (route != null) context.go(route);
            });
          }
        });
  }

  Future<void> _publishBooking() async {
    if (_isPublishing || _isPublished) return;

    setState(() {
      _isPublishing = true;
      _error = null;
      _statusMessage = 'Envoi en cours…';
    });

    try {
      final draft = widget.draftBooking!;
      // Vérifier les coordonnées de pickup
      final pickupLoc = draft.pickupLocation;
      if (pickupLoc.isEmpty) {
        throw Exception('Adresse de départ invalide');
      }

      final pickupLat = _locationCoord(
        pickupLoc['lat'] ?? pickupLoc['latitude'],
      );
      final pickupLng = _locationCoord(
        pickupLoc['lng'] ?? pickupLoc['longitude'] ?? pickupLoc['lon'],
      );

      if (pickupLat == null || pickupLng == null) {
        throw Exception('Coordonnées de départ invalides');
      }

      // Vérifier qu'il n'y a pas déjà une course active (non bloquant si réseau instable)
      final clientId = draft.clientId;
      if (clientId != null && clientId.isNotEmpty) {
        try {
          final active = await _firestoreService.findActiveClientBooking(
            clientId: clientId,
            clientPhoneE164: draft.clientPhone,
          );
          if (active != null && active.bookingId != null) {
            if (!mounted) return;
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: const Text('Vous avez déjà une course en cours.'),
                backgroundColor: AppTheme.primaryOrange,
              ),
            );
            context.go('/driver-selection/${active.bookingId}');
            return;
          }
        } catch (e) {
          debugPrint('findActiveClientBooking ignoré (publication): $e');
        }
      }

      // Réutiliser les données de l'étape confirmation — pas de re-fetch Google Maps
      final normalizedPickup = FirestorePayloadHelper.normalizeLocationMap(
        draft.pickupLocation,
      );
      final normalizedDestination = draft.destinationLocation != null
          ? FirestorePayloadHelper.normalizeLocationMap(
              draft.destinationLocation,
            )
          : null;

      // Position client : draft d'abord, sinon pickup (évite GPS bloquant sur web)
      Map<String, dynamic>? clientLocationMap = draft.clientLocation;
      if (clientLocationMap == null || clientLocationMap.isEmpty) {
        clientLocationMap = normalizedPickup;
      } else {
        clientLocationMap = FirestorePayloadHelper.normalizeLocationMap(
          clientLocationMap,
        );
      }
      if (!kIsWeb &&
          (clientLocationMap.isEmpty ||
              clientLocationMap['latitude'] == null)) {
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
      }

      final normalizedRoute = FirestorePayloadHelper.normalizeRouteCoordinates(
        draft.routeCoordinates,
      );

      // Créer le booking complet à partir du draft confirmé
      final bookingToCreate = Booking(
        status: 'pending',
        pickupAddress: draft.pickupAddress,
        pickupLocation: normalizedPickup,
        destinationAddress: draft.destinationAddress,
        destinationLocation: normalizedDestination,
        stops: draft.stops,
        clientId: draft.clientId,
        clientName: draft.clientName,
        clientPhone: draft.clientPhone,
        clientLocation: clientLocationMap,
        serviceType: draft.serviceType,
        taxiCategory: draft.taxiCategory,
        rideMode: 'solo',
        seatsRequested: 1,
        paymentMethod: draft.paymentMethod,
        paymentTiming: draft.paymentTiming,
        estimatedPrice: draft.estimatedPrice,
        quotedPrice: draft.quotedPrice ?? draft.estimatedPrice,
        lockedPrice: draft.lockedPrice ?? draft.estimatedPrice,
        priceQuoteSnapshot: draft.priceQuoteSnapshot,
        estimatedDistance: draft.estimatedDistance,
        estimatedDuration: draft.estimatedDuration,
        routeCoordinates: normalizedRoute,
        payerName: draft.payerName,
        payerPhone: draft.payerPhone,
        passengerName: draft.passengerName,
        passengerPhone: draft.passengerPhone,
        isPaidForSomeoneElse: draft.isPaidForSomeoneElse,
        scheduledDateTime: draft.scheduledDateTime,
      );

      // Créer le booking dans Firestore
      _bookingId = await _firestoreService.createBooking(bookingToCreate);
      BookingPublicationDraftStore.clear();
      AppAnalyticsService.logBookingCreated(
        paymentMethod: draft.paymentMethod,
        value: draft.estimatedPrice,
      );

      if (draft.paymentTiming == 'now' && draft.clientId != null) {
        final clientId = draft.clientId!;
        final rideEst = draft.estimatedPrice ?? 0.0;
        final outstanding = await ClientOutstandingService.getOutstandingAmount(
          clientId,
        );
        final totalDue = rideEst + outstanding;
        if (draft.paymentMethod == 'wallet') {
          final ok = await WalletService.debitClientWallet(
            clientId: clientId,
            amount: totalDue,
            bookingId: _bookingId!,
            description: outstanding > 0
                ? 'Réservation + régularisation (${outstanding.toStringAsFixed(0)} F)'
                : 'Paiement immédiat réservation',
          );
          if (!ok) {
            await _firestoreService.updateBooking(_bookingId!, {
              'status': 'cancelled',
              'cancelReason': 'wallet_debit_failed',
              'cancelledBy': 'system',
            });
            throw Exception(
              'Débit portefeuille impossible. Rechargez votre solde.',
            );
          }
          await _firestoreService.updateBooking(_bookingId!, {
            'walletPrepaidAmount': totalDue,
            'walletPrepaidRideAmount': rideEst,
            if (outstanding > 0) 'walletPrepaidOutstandingAmount': outstanding,
          });
          if (outstanding > 0) {
            await ClientOutstandingService.settleAllPendingForClient(
              clientId: clientId,
              settlementBookingId: _bookingId!,
            );
          }
        } else if (draft.paymentMethod != null &&
            draft.paymentMethod != 'cash') {
          await _paymentService.recordPaymentTransaction(
            bookingId: _bookingId!,
            paymentMethod: draft.paymentMethod!,
            status: 'pending',
            amount: totalDue,
          );
        }
      }

      if (!mounted) return;

      // Enchaîner directement la recherche chauffeur (sans rechargement de page)
      await _afterBookingPublished(
        bookingId: _bookingId!,
        publishedBooking: bookingToCreate,
        pickupLat: pickupLat,
        pickupLng: pickupLng,
      );
      return;
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = FirestoreErrorHelper.userFriendlyMessage(e);
        _isPublishing = false;
        _statusMessage = 'Erreur lors de la publication';
      });
      HapticFeedbackHelper.error();
    }
  }

  /// Après création Firestore : démarre le matching sans recharger la page
  /// (évite un second appel Firestore immédiat qui échouait parfois sur le web).
  Future<void> _afterBookingPublished({
    required String bookingId,
    required Booking publishedBooking,
    required double pickupLat,
    required double pickupLng,
  }) async {
    _bookingId = bookingId;
    _loadedBooking = Booking(
      bookingId: bookingId,
      status: publishedBooking.status,
      pickupAddress: publishedBooking.pickupAddress,
      pickupLocation: publishedBooking.pickupLocation,
      destinationAddress: publishedBooking.destinationAddress,
      destinationLocation: publishedBooking.destinationLocation,
      stops: publishedBooking.stops,
      clientId: publishedBooking.clientId,
      clientName: publishedBooking.clientName,
      clientPhone: publishedBooking.clientPhone,
      clientLocation: publishedBooking.clientLocation,
      serviceType: publishedBooking.serviceType,
      taxiCategory: publishedBooking.taxiCategory,
      rideMode: publishedBooking.rideMode,
      seatsRequested: publishedBooking.seatsRequested,
      paymentMethod: publishedBooking.paymentMethod,
      paymentTiming: publishedBooking.paymentTiming,
      estimatedPrice: publishedBooking.estimatedPrice,
      lockedPrice: publishedBooking.lockedPrice,
      quotedPrice: publishedBooking.quotedPrice,
      priceQuoteSnapshot: publishedBooking.priceQuoteSnapshot,
      estimatedDistance: publishedBooking.estimatedDistance,
      estimatedDuration: publishedBooking.estimatedDuration,
      routeCoordinates: publishedBooking.routeCoordinates,
      payerName: publishedBooking.payerName,
      payerPhone: publishedBooking.payerPhone,
      passengerName: publishedBooking.passengerName,
      passengerPhone: publishedBooking.passengerPhone,
      isPaidForSomeoneElse: publishedBooking.isPaidForSomeoneElse,
      scheduledDateTime: publishedBooking.scheduledDateTime,
    );

    if (!mounted) return;
    setState(() {
      _isPublished = true;
      _isPublishing = false;
      _isSearching = true;
      _error = null;
      _statusMessage = 'Recherche d\'un chauffeur près de vous…';
    });

    _startBookingStatusWatch(bookingId);
    _startBatchMatching(
      bookingId: bookingId,
      pickupLat: pickupLat,
      pickupLng: pickupLng,
      existingBooking: _loadedBooking,
    );
  }

  Future<void> _loadExistingBooking() async {
    final id = widget.existingBookingId!;
    final booking = await _firestoreService.getBooking(id);
    if (!mounted) return;
    if (booking == null) {
      setState(() {
        _error = 'Réservation introuvable';
        _isPublishing = false;
      });
      return;
    }
    if (booking.status == 'cancelled' || booking.status == 'rejected') {
      setState(() {
        _error = 'Cette réservation n\'est plus disponible';
        _isPublishing = false;
      });
      return;
    }
    if (booking.status == 'accepted' ||
        booking.status == 'in_progress' ||
        booking.status == 'completed') {
      if (mounted) {
        final route =
            BookingNavigationHelper.clientRouteForBooking(booking) ??
            '${BookingNavigationHelper.waitingDriverPrefix}/${booking.bookingId ?? id}';
        context.go(route);
      }
      return;
    }
    _bookingId = booking.bookingId ?? id;
    _loadedBooking = booking;
    _startBookingStatusWatch(_bookingId!);
    final pickupLoc = booking.pickupLocation;
    final pickupLat = _locationCoord(pickupLoc['lat'] ?? pickupLoc['latitude']);
    final pickupLng = _locationCoord(
      pickupLoc['lng'] ?? pickupLoc['longitude'] ?? pickupLoc['lon'],
    );
    if (pickupLat == null || pickupLng == null) {
      setState(() {
        _error = 'Coordonnées de départ invalides';
        _isPublishing = false;
      });
      return;
    }
    setState(() {
      _isPublished = true;
      _isPublishing = false;
      _isSearching = true;
      _statusMessage = 'Recherche d\'un chauffeur près de vous…';
    });
    _startBatchMatching(
      bookingId: _bookingId!,
      pickupLat: pickupLat.toDouble(),
      pickupLng: pickupLng.toDouble(),
      existingBooking: booking,
    );
  }

  void _startBatchMatching({
    required String bookingId,
    required double pickupLat,
    required double pickupLng,
    Booking? existingBooking,
    bool restartCycle = false,
  }) {
    final draft = widget.draftBooking;
    final updatedBooking =
        existingBooking ??
        Booking(
          bookingId: bookingId,
          status: draft!.status,
          pickupAddress: draft.pickupAddress,
          pickupLocation: draft.pickupLocation,
          destinationAddress: draft.destinationAddress,
          destinationLocation: draft.destinationLocation,
          stops: draft.stops,
          clientId: draft.clientId,
          clientName: draft.clientName,
          clientPhone: draft.clientPhone,
          clientLocation: draft.clientLocation,
          serviceType: draft.serviceType,
          taxiCategory: draft.taxiCategory,
          rideMode: 'solo',
          seatsRequested: 1,
          paymentMethod: draft.paymentMethod,
          paymentTiming: draft.paymentTiming,
          estimatedPrice: draft.estimatedPrice,
          estimatedDistance: draft.estimatedDistance,
          estimatedDuration: draft.estimatedDuration,
          payerName: draft.payerName,
          payerPhone: draft.payerPhone,
          passengerName: draft.passengerName,
          passengerPhone: draft.passengerPhone,
          isPaidForSomeoneElse: draft.isPaidForSomeoneElse,
          scheduledDateTime: draft.scheduledDateTime,
        );

    // Démarrer le timer uniquement au premier cycle.
    if (!restartCycle) {
      _startTimer();
    }

    // Lancer le batch matching
    _matchingSubscription = _batchMatchingService
        .startBatchMatching(
          booking: updatedBooking,
          pickupLat: pickupLat,
          pickupLng: pickupLng,
          initialRadiusKm: 5.0,
          timeoutSeconds: BatchMatchingService.defaultTimeoutSeconds,
          maxDriversPerBatch: 10,
        )
        .listen(
          (state) {
            if (!mounted) return;
            _animateProgressForStatus(state.status);
            setState(() {
              _currentState = state;
              _statusMessage = state.message;

              // Le surge multiplier sera mis à jour automatiquement par le service
              // On peut le récupérer depuis le booking si nécessaire

              if (state.status == BatchMatchingStatus.accepted) {
                _onDriverAccepted();
              } else if (state.status == BatchMatchingStatus.failed) {
                _onMatchingFailed(
                  booking: updatedBooking,
                  pickupLat: pickupLat,
                  pickupLng: pickupLng,
                );
              }
            });
          },
          onError: (error) {
            if (!mounted) return;
            setState(() {
              _error = FirestoreErrorHelper.userFriendlyMessage(error);
              _isSearching = false;
            });
          },
          onDone: () {
            // Le stream se termine naturellement par cycle (succès/échec).
            // En cas d'échec, la relance est gérée par _onMatchingFailed().
          },
        );
  }

  void _animateProgressForStatus(BatchMatchingStatus status) {
    final target = switch (status) {
      BatchMatchingStatus.searching => 0.45,
      BatchMatchingStatus.timeout => 0.72,
      BatchMatchingStatus.expanding => 0.88,
      BatchMatchingStatus.accepted => 1.0,
      BatchMatchingStatus.failed => 1.0,
    };
    _progressController.animateTo(
      target,
      duration: const Duration(milliseconds: 650),
      curve: Curves.easeOutCubic,
    );
  }

  void _startTimer() {
    _elapsedSeconds = 0;
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      setState(() {
        _elapsedSeconds++;
        if (_elapsedSeconds >= _searchTimeLimitSeconds) {
          _showCallDrebaSuggestion = true;
        }
      });
    });
  }

  void _onDriverAccepted() {
    if (_bookingId != null) {
      AppAnalyticsService.logDriverAccepted(bookingId: _bookingId);
      AppAnalyticsService.logRidePhase(
        phase: 'driver_accepted',
        bookingId: _bookingId,
      );
    }
    if (_navigatedToActiveRide) return;
    _navigatedToActiveRide = true;
    _timer?.cancel();
    _matchingSubscription?.cancel();
    _animateProgressForStatus(BatchMatchingStatus.accepted);
    HapticFeedbackHelper.success();

    final bookingId = _bookingId;
    if (bookingId == null) return;
    if (mounted) setState(() => _showFoundOverlay = true);
    Future.delayed(const Duration(milliseconds: 1400), () {
      if (!mounted) return;
      context.go('${BookingNavigationHelper.activeRidePrefix}/$bookingId');
    });
  }

  void _onMatchingFailed({
    required Booking booking,
    required double pickupLat,
    required double pickupLng,
  }) {
    _animateProgressForStatus(BatchMatchingStatus.failed);
    _matchingSubscription?.cancel();
    if (_isRestartingSearchCycle) return;

    _matchingFailureRetries++;
    if (_matchingFailureRetries >= _maxMatchingFailureRetries) {
      if (mounted) {
        setState(() {
          _isSearching = false;
          _isMatchingFailure = true;
          _showCallDrebaSuggestion = true;
          _statusMessage =
              'Aucun chauffeur disponible. Appelez Dréba ou réessayez plus tard.';
        });
      }
      return;
    }

    _isRestartingSearchCycle = true;
    HapticFeedbackHelper.light();
    if (mounted) {
      setState(() {
        _isSearching = true;
        _error = null;
        _isMatchingFailure = false;
        _showCallDrebaSuggestion = true;
        _statusMessage =
            'Aucun chauffeur disponible pour l\'instant. Nouvelle recherche en cours...';
      });
    }
    Future.delayed(const Duration(seconds: 2), () {
      if (!mounted || _bookingId == null) {
        _isRestartingSearchCycle = false;
        return;
      }
      _startBatchMatching(
        bookingId: _bookingId!,
        pickupLat: pickupLat,
        pickupLng: pickupLng,
        existingBooking: booking,
        restartCycle: true,
      );
      _isRestartingSearchCycle = false;
    });
  }

  void _cancel() {
    if (_isCancelling) return;
    HapticFeedbackHelper.light();
    _performCancel();
  }

  bool _isCancelling = false;

  Future<void> _performCancel() async {
    if (_isCancelling) return;
    setState(() => _isCancelling = true);
    try {
      _matchingSubscription?.cancel();
      _bookingStatusSubscription?.cancel();
      _timer?.cancel();
      if (_bookingId != null) {
        await _firestoreService.cancelBooking(
          _bookingId!,
          cancelReason: 'client_cancelled',
          cancelledBy: 'client',
        );
      }
    } catch (e) {
      debugPrint('cancelBooking: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Annulation impossible: $e'),
            backgroundColor: AppTheme.errorRed,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isCancelling = false);
        AppNavigationHelper.exitToClientDashboard(context);
      }
    }
  }

  /// Au clic sur Fermer : annuler la demande ou rester sur la page (pas de réduction).
  Future<void> _onClosePressed() async {
    HapticFeedbackHelper.light();
    if (!mounted) return;

    if (_bookingId == null) {
      final quit = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => AlertDialog(
          title: const Text('Annuler la préparation ?'),
          content: const Text(
            'Votre demande n\'a pas encore été publiée. Voulez-vous quitter ?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Non'),
            ),
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Oui, quitter'),
            ),
          ],
        ),
      );
      if (quit == true && mounted) {
        AppNavigationHelper.exitToClientDashboard(context);
      }
      return;
    }

    final cancel = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: const Text('Course en cours'),
        content: const Text(
          'La recherche de chauffeur est en cours. Pour quitter, vous devez annuler la demande.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Continuer l\'attente'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: FilledButton.styleFrom(
              backgroundColor: AppTheme.errorRed,
              foregroundColor: Colors.white,
            ),
            child: const Text('Annuler la demande'),
          ),
        ],
      ),
    );

    if (cancel == true && mounted) {
      await _performCancel();
    }
  }

  Future<void> _ensureRoutePolyline(Booking? booking) async {
    if (booking == null) return;
    final pickup = _latLngFromMap(booking.pickupLocation);
    final destination = _latLngFromMap(booking.destinationLocation);
    if (pickup == null || destination == null) return;

    final cacheKey =
        '${pickup.latitude}_${pickup.longitude}_${destination.latitude}_${destination.longitude}';
    if (_routeCacheKey == cacheKey && _routePoints != null) return;
    _routeCacheKey = cacheKey;

    // Réutiliser la polyline déjà calculée à l'étape confirmation
    final stored = booking.routeCoordinates;
    if (stored != null && stored.length >= 2) {
      final points = stored
          .where((p) => p.length >= 2)
          .map((p) => LatLng(p[0], p[1]))
          .toList();
      if (points.length >= 2 && mounted) {
        setState(() => _routePoints = points);
        return;
      }
    }

    final route = await RouteService.calculateRoute(
      startLat: pickup.latitude,
      startLng: pickup.longitude,
      endLat: destination.latitude,
      endLng: destination.longitude,
    );
    if (!mounted) return;
    setState(() {
      _routePoints = RouteService.displayPolyline(route);
    });
  }

  void _retry() {
    final existingId = _bookingId;
    final existingBooking = _loadedBooking;

    setState(() {
      _error = null;
      _isMatchingFailure = false;
      _isSearching = existingId != null;
      _showCallDrebaSuggestion = false;
      _currentState = null;
      if (existingId == null) {
        _isPublished = false;
      }
    });

    if (existingId != null && existingBooking != null) {
      final pickupLoc = existingBooking.pickupLocation;
      final pickupLat = _locationCoord(
        pickupLoc['lat'] ?? pickupLoc['latitude'],
      );
      final pickupLng = _locationCoord(
        pickupLoc['lng'] ?? pickupLoc['longitude'] ?? pickupLoc['lon'],
      );
      if (pickupLat == null || pickupLng == null) {
        setState(() {
          _error = 'Coordonnées de départ invalides';
          _isSearching = false;
        });
        return;
      }
      _matchingFailureRetries = 0;
      _startBatchMatching(
        bookingId: existingId,
        pickupLat: pickupLat,
        pickupLng: pickupLng,
        existingBooking: existingBooking,
        restartCycle: true,
      );
      return;
    }

    _publishBooking();
  }

  @override
  Widget build(BuildContext context) {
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

    return PopScope(
      canPop: _bookingId == null && !_isPublished,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        _onClosePressed();
      },
      child: Scaffold(
        backgroundColor: theme.scaffoldBackgroundColor,
        appBar: AppBar(
          backgroundColor: appBarBg,
          elevation: 0,
          leading: (_isPublishing && _error == null)
              ? null
              : IconButton(
                  icon: Icon(Icons.close, color: appBarFg),
                  onPressed: _onClosePressed,
                  tooltip: 'Fermer',
                ),
          title: Text(
            bookingSearchTitle(
              isPublishing: _isPublishing,
              showFound: _showFoundOverlay,
              state: _currentState,
            ),
            style: GoogleFonts.inter(
              fontSize: ResponsiveHelper.subtitleFontSize(context) + 2,
              fontWeight: FontWeight.w700,
              color: titleColor,
            ),
          ),
        ),
        body: Stack(
          children: [
            _buildContent(),
            const Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: ConnectivityBanner(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildContent() {
    if (_error != null && !_isSearching && !_isPublishing) {
      return _buildErrorState();
    }
    // Nouveau comportement : une seule mise en page fluide
    // avec la même carte pleine écran, dès la publication
    // puis pendant toute la phase de recherche.
    return _buildSearchingState();
  }

  Booking? get _bookingForMap => widget.draftBooking ?? _loadedBooking;

  static LatLng? _latLngFromMap(Map<String, dynamic>? map) {
    if (map == null || map.isEmpty) return null;
    final lat = map['lat'] ?? map['latitude'];
    final lng = map['lng'] ?? map['longitude'] ?? map['lon'];
    if (lat is! num || lng is! num) return null;
    return LatLng(lat.toDouble(), lng.toDouble());
  }

  int _targetSimulatedCarsCount(BatchMatchingState? state) {
    final found = state?.driversFound ?? 0;
    final notified = state?.driversNotified ?? 0;
    final top = state?.topMatches?.length ?? 0;
    final raw = math.max(found, math.max(notified, top + 2));
    final boosted = raw + (found / 2).round();
    return boosted.clamp(4, 13);
  }

  LatLng _offsetByMeters(LatLng origin, double meters, double bearingDeg) {
    const earthRadiusM = 6378137.0;
    final bearing = bearingDeg * math.pi / 180.0;
    final dist = meters / earthRadiusM;
    final lat1 = origin.latitude * math.pi / 180.0;
    final lon1 = origin.longitude * math.pi / 180.0;
    final lat2 = math.asin(
      math.sin(lat1) * math.cos(dist) +
          math.cos(lat1) * math.sin(dist) * math.cos(bearing),
    );
    final lon2 =
        lon1 +
        math.atan2(
          math.sin(bearing) * math.sin(dist) * math.cos(lat1),
          math.cos(dist) - math.sin(lat1) * math.sin(lat2),
        );
    return LatLng(lat2 * 180.0 / math.pi, lon2 * 180.0 / math.pi);
  }

  Marker _buildSimulatedCarMarker({
    required int index,
    required LatLng center,
    required double searchRadiusMeters,
  }) {
    const serviceCycle = ['SIMPLE', 'STANDARD', 'VIP'];
    final serviceType = serviceCycle[index % serviceCycle.length];
    final baseBearing = (index * 41) % 360;
    final speed = 1.8 + (index % 4) * 0.45;
    final bearing = (baseBearing + _simulatedTrafficTick * speed) % 360;
    final ring = 220 + (index % 5) * 80;
    final wobble =
        math.sin((_simulatedTrafficTick * 0.45) + index * 0.7) * 24.0;
    final radius = (ring + wobble)
        .clamp(120.0, math.max(220.0, searchRadiusMeters * 0.55))
        .toDouble();
    final position = _offsetByMeters(center, radius, bearing);
    final safePosition = MapBounds.containsPosition(position)
        ? position
        : center;
    final icon =
        DriverIconHelper.getCachedMapIcon(serviceType) ??
        BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueOrange);
    return Marker(
      markerId: MarkerId('sim_driver_$index'),
      position: safePosition,
      icon: icon,
      flat: true,
      rotation: bearing,
      anchor: const Offset(0.5, 0.5),
      zIndexInt: 3,
    );
  }

  List<Marker> _buildMatchingMapMarkers(
    BatchMatchingState? state, {
    required LatLng? center,
    required double searchRadiusMeters,
  }) {
    if (center == null) return const <Marker>[];
    final markers = <Marker>[];
    final matches = state?.topMatches;
    final booking = _bookingForMap;
    final simulatedCount = _targetSimulatedCarsCount(state);
    for (var i = 0; i < simulatedCount; i++) {
      markers.add(
        _buildSimulatedCarMarker(
          index: i,
          center: center,
          searchRadiusMeters: searchRadiusMeters,
        ),
      );
    }

    if (matches != null && matches.isNotEmpty) {
      final topThree = matches.take(3).toList();
      for (var i = 0; i < topThree.length; i++) {
        final loc = _latLngFromMap(topThree[i].driver.location);
        if (loc == null) continue;
        final serviceType =
            topThree[i].driver.serviceType ??
            booking?.serviceType ??
            booking?.taxiCategory;
        final icon =
            DriverIconHelper.getCachedMapIcon(serviceType) ??
            BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueOrange);
        markers.add(
          Marker(
            markerId: MarkerId('real_match_$i'),
            position: loc,
            icon: icon,
            flat: true,
            anchor: const Offset(0.5, 0.5),
            zIndexInt: 10 - i,
          ),
        );
      }
    }
    return markers;
  }

  Widget _buildSearchingState() {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final booking = _bookingForMap;
    final state = _currentState;
    final pickup = _latLngFromMap(booking?.pickupLocation);
    final destination = _latLngFromMap(booking?.destinationLocation);
    final clientLocation = _latLngFromMap(booking?.clientLocation) ?? pickup;
    final routePoints = _routePoints;
    if (booking != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _ensureRoutePolyline(booking);
      });
    }
    final cardBg = isDark ? AppTheme.darkCard : Colors.white;
    final detailsBg = isDark ? AppTheme.darkSurfaceContainer : Colors.grey[50]!;
    final subtleBg = isDark ? AppTheme.darkSurfaceContainer : Colors.grey[100]!;
    final textPrimary = isDark ? Colors.white : const Color(0xFF0F172A);
    final textSecondary = isDark
        ? AppTheme.darkTextSecondary
        : const Color(0xFF475569);
    final hp = ResponsiveHelper.horizontalPadding(context);
    final sp = ResponsiveHelper.spacing(context);
    final bottomInset = MediaQuery.of(context).padding.bottom;
    final searchRadiusM = ((state?.currentRadius ?? 5.0) * 1000).clamp(
      800.0,
      15000.0,
    );
    final tripPrice =
        (booking?.lockedPrice ??
                booking?.quotedPrice ??
                booking?.estimatedPrice)
            ?.toStringAsFixed(0) ??
        '0';
    final surge = _surgeMultiplier ?? booking?.surgeMultiplier;
    final pickupAddress = booking?.pickupAddress ?? 'Départ non défini';
    final destinationAddress =
        booking?.destinationAddress ?? 'Destination non définie';
    final driversFound = state?.driversFound ?? 0;
    final driversNotified = state?.driversNotified ?? 0;
    final requestSent = _isPublished || _isSearching;
    final driversContacted =
        driversNotified > 0 || (driversFound > 0 && requestSent);
    final waitingResponse =
        driversContacted && state?.status != BatchMatchingStatus.accepted;
    final searchTitle = bookingSearchTitle(
      isPublishing: _isPublishing,
      showFound: _showFoundOverlay,
      state: state,
    );
    final searchSubtitle = bookingSearchSubtitle(
      isPublishing: _isPublishing,
      state: state,
      elapsedSeconds: _elapsedSeconds,
      fallbackMessage: _statusMessage,
    );

    return Stack(
      fit: StackFit.expand,
      children: [
        Positioned.fill(
          child: ModernMapWidget(
            pickupLocation: pickup,
            destinationLocation: destination,
            clientLocation: clientLocation,
            customMarkers: _buildMatchingMapMarkers(
              state,
              center: clientLocation ?? pickup ?? destination,
              searchRadiusMeters: searchRadiusM,
            ),
            routePointsForAnimation: routePoints,
            polylines: routePoints != null && routePoints.length >= 2
                ? [
                    Polyline(
                      polylineId: const PolylineId('publication_route'),
                      points: routePoints,
                      width: 4,
                      color: AppTheme.primaryOrange,
                      geodesic: true,
                    ),
                  ]
                : null,
            show3DEffect: false,
            showMyLocationButton: false,
            showZoomControls: false,
            scrollGesturesEnabled: false,
            zoomGesturesEnabled: false,
            animatePulse: false,
            searchRadiusMeters: searchRadiusM,
          ),
        ),
        if (_showFoundOverlay) const BookingDriverFoundOverlay(),
        Align(
          alignment: Alignment.bottomCenter,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(context).size.height * 0.46,
            ),
            child: Container(
              width: double.infinity,
              padding: EdgeInsets.fromLTRB(hp, 10, hp, bottomInset + 16),
              decoration: BoxDecoration(
                color: cardBg,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(20),
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(isDark ? 0.35 : 0.12),
                    blurRadius: 26,
                    offset: const Offset(0, -8),
                  ),
                ],
              ),
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Container(
                        width: 46,
                        height: 6,
                        decoration: BoxDecoration(
                          color: isDark
                              ? AppTheme.darkBorder
                              : Colors.grey[300],
                          borderRadius: BorderRadius.circular(999),
                        ),
                      ),
                    ),
                    SizedBox(height: sp * 1.2),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(
                          child: AnimatedSwitcher(
                            duration: const Duration(milliseconds: 320),
                            transitionBuilder: (child, animation) {
                              return FadeTransition(
                                opacity: animation,
                                child: SlideTransition(
                                  position: Tween<Offset>(
                                    begin: const Offset(0, 0.15),
                                    end: Offset.zero,
                                  ).animate(animation),
                                  child: child,
                                ),
                              );
                            },
                            child: Column(
                              key: ValueKey(searchTitle),
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  searchTitle,
                                  style: GoogleFonts.inter(
                                    fontSize: 20,
                                    fontWeight: FontWeight.w800,
                                    color: textPrimary,
                                    letterSpacing: -0.3,
                                  ),
                                ),
                                if (searchSubtitle != null) ...[
                                  SizedBox(height: sp * 0.35),
                                  Text(
                                    searchSubtitle,
                                    style: GoogleFonts.inter(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w500,
                                      color: textSecondary,
                                      height: 1.3,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                        if ((_isSearching || _isPublishing) &&
                            !_showFoundOverlay)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: subtleBg,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: _isPublishing
                                ? SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2.5,
                                      color: AppTheme.accentGold,
                                    ),
                                  )
                                : Text(
                                    bookingSearchElapsedLabel(_elapsedSeconds),
                                    style: GoogleFonts.inter(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                      color: textPrimary,
                                      fontFeatures: const [
                                        FontFeature.tabularFigures(),
                                      ],
                                    ),
                                  ),
                          ),
                      ],
                    ),
                    SizedBox(height: sp * 1.1),
                    BookingSearchTimeline(
                      isPublishing: _isPublishing,
                      requestSent: requestSent,
                      driversNotified: driversContacted,
                      waitingResponse: waitingResponse,
                      isDark: isDark,
                    ),
                    if (state?.topMatch != null) ...[
                      SizedBox(height: sp),
                      _buildTopMatchPreview(state!.topMatch!, isDark),
                    ],
                    SizedBox(height: sp * 1.1),
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: detailsBg,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: isDark
                              ? AppTheme.darkBorder
                              : Colors.grey[200]!,
                        ),
                      ),
                      child: Column(
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                'Détails de la course',
                                style: GoogleFonts.inter(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0.8,
                                  color: textSecondary,
                                ),
                              ),
                              Text(
                                '$tripPrice FCFA',
                                style: GoogleFonts.inter(
                                  fontSize: 22,
                                  fontWeight: FontWeight.w800,
                                  color: textPrimary,
                                ),
                              ),
                            ],
                          ),
                          if (surge != null && surge > 1.0) ...[
                            const SizedBox(height: 8),
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 8,
                              ),
                              decoration: BoxDecoration(
                                color: AppTheme.primaryOrange.withValues(
                                  alpha: 0.12,
                                ),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                'Forte demande : tarif majoré x${surge.toStringAsFixed(2)}',
                                style: GoogleFonts.inter(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: AppTheme.primaryOrange,
                                ),
                              ),
                            ),
                          ],
                          const SizedBox(height: 14),
                          Row(
                            children: [
                              Container(
                                width: 10,
                                height: 10,
                                decoration: BoxDecoration(
                                  color: AppTheme.primaryGreen,
                                  shape: BoxShape.circle,
                                  boxShadow: [
                                    BoxShadow(
                                      color: AppTheme.primaryGreen.withOpacity(
                                        0.35,
                                      ),
                                      blurRadius: 6,
                                      spreadRadius: 3,
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  pickupAddress,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: GoogleFonts.inter(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                    color: textSecondary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              Transform.rotate(
                                angle: 0.785398,
                                child: Container(
                                  width: 10,
                                  height: 10,
                                  decoration: BoxDecoration(
                                    color: AppTheme.accentGold,
                                    boxShadow: [
                                      BoxShadow(
                                        color: AppTheme.accentGold.withOpacity(
                                          0.4,
                                        ),
                                        blurRadius: 6,
                                        spreadRadius: 3,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  destinationAddress,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: GoogleFonts.inter(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                    color: textSecondary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    SizedBox(height: sp),
                    SizedBox(
                      height: 54,
                      child: ElevatedButton(
                        onPressed: _cancel,
                        style: ElevatedButton.styleFrom(
                          elevation: 0,
                          backgroundColor: isDark
                              ? AppTheme.darkSurfaceContainer
                              : Colors.grey[100],
                          foregroundColor: textPrimary,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: Text(
                          'Annuler la recherche',
                          style: GoogleFonts.inter(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                    if (_showCallDrebaSuggestion) ...[
                      const SizedBox(height: 10),
                      TextButton.icon(
                        onPressed: () async {
                          final uri = Uri.parse('tel:$_drebaPhone');
                          if (await canLaunchUrl(uri)) {
                            await launchUrl(
                              uri,
                              mode: LaunchMode.externalApplication,
                            );
                          }
                        },
                        icon: const Icon(Icons.phone_in_talk_rounded),
                        label: const Text('Appeler Dreba'),
                        style: TextButton.styleFrom(
                          foregroundColor: AppTheme.primaryOrange,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildTopMatchPreview(DriverMatch match, bool isDark) {
    final driver = match.driver;
    final name = (driver.fullName).trim().isNotEmpty
        ? driver.fullName.trim()
        : 'Chauffeur Dréba';
    final distanceKm = match.distanceKm;
    final cardBg = isDark ? AppTheme.darkSurfaceContainer : Colors.white;
    final border = isDark ? AppTheme.darkBorder : Colors.grey.shade200;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: border),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: AppTheme.primaryGreen.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(
              Icons.local_taxi_rounded,
              color: AppTheme.primaryGreen,
              size: 22,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Meilleur profil à proximité',
                  style: GoogleFonts.inter(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.primaryGreen,
                    letterSpacing: 0.3,
                  ),
                ),
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.inter(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  'À ${distanceKm.toStringAsFixed(1)} km — en attente de réponse',
                  style: GoogleFonts.inter(
                    fontSize: 12,
                    color: isDark
                        ? AppTheme.darkTextSecondary
                        : Colors.grey.shade600,
                  ),
                ),
              ],
            ),
          ),
          ScoreBadge(score: match.matchScore, showPercentage: true),
        ],
      ),
    ).animate().fadeIn(duration: 350.ms).slideY(begin: 0.08, end: 0);
  }

  // ignore: unused_element
  Widget _buildTopMatchCard(DriverMatch match) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cardBg = isDark ? AppTheme.darkCard : Colors.white;
    final secondaryColor = isDark
        ? AppTheme.darkTextSecondary
        : Colors.grey[600]!;

    final hp = ResponsiveHelper.horizontalPadding(context);
    final sp = ResponsiveHelper.spacing(context);
    final br = ResponsiveHelper.borderRadius(context);
    final titleSize = ResponsiveHelper.subtitleFontSize(context);
    final bodySize = ResponsiveHelper.bodyFontSize(context);
    final iconSize = ResponsiveHelper.iconSize(context);
    return Container(
          padding: EdgeInsets.all(hp * 1.25),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [
                AppTheme.primaryGreen.withOpacity(0.1),
                AppTheme.primaryGreen.withOpacity(0.05),
              ],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(br * 1.5),
            border: Border.all(
              color: AppTheme.primaryGreen.withOpacity(0.3),
              width: ResponsiveHelper.borderWidth(context),
            ),
            boxShadow: ResponsiveHelper.cardShadows(context),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: EdgeInsets.all(sp),
                    decoration: BoxDecoration(
                      color: AppTheme.accentGold.withOpacity(0.2),
                      borderRadius: BorderRadius.circular(br * 0.9),
                    ),
                    child: Icon(
                      Icons.star,
                      color: AppTheme.accentGold,
                      size: iconSize,
                    ),
                  ),
                  SizedBox(width: sp),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Meilleur match trouvé',
                          style: GoogleFonts.inter(
                            fontSize: titleSize + 2,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.primaryGreen,
                          ),
                        ),
                        SizedBox(height: sp * 0.5),
                        Text(
                          'En attente de réponse...',
                          style: GoogleFonts.inter(
                            fontSize: bodySize - 2,
                            color: secondaryColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                  ScoreBadge(score: match.matchScore, showPercentage: true),
                ],
              ),
              SizedBox(height: sp * 2),
              Container(
                padding: EdgeInsets.all(sp * 1.5),
                decoration: BoxDecoration(
                  color: cardBg,
                  borderRadius: BorderRadius.circular(br),
                ),
                child: Row(
                  children: [
                    Container(
                      width: iconSize * 2,
                      height: iconSize * 2,
                      decoration: BoxDecoration(
                        color: AppTheme.primaryGreen.withOpacity(0.1),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.person,
                        color: AppTheme.primaryGreen,
                        size: iconSize + 4,
                      ),
                    ),
                    SizedBox(width: sp),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${match.driver.firstName} ${match.driver.lastName}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            softWrap: false,
                            style: GoogleFonts.inter(
                              fontSize: bodySize + 2,
                              fontWeight: FontWeight.w700,
                              color: theme.colorScheme.onSurface,
                            ),
                          ),
                          SizedBox(height: sp * 0.5),
                          Row(
                            children: [
                              Icon(
                                Icons.location_on,
                                size: iconSize - 6,
                                color: secondaryColor,
                              ),
                              SizedBox(width: sp * 0.5),
                              Text(
                                _formatDistance(match.distanceKm),
                                style: GoogleFonts.inter(
                                  fontSize: bodySize - 1,
                                  color: secondaryColor,
                                ),
                              ),
                              SizedBox(width: sp),
                              Icon(
                                Icons.access_time,
                                size: iconSize - 6,
                                color: secondaryColor,
                              ),
                              SizedBox(width: sp * 0.5),
                              Text(
                                '${match.estimatedMinutes} min',
                                style: GoogleFonts.inter(
                                  fontSize: bodySize - 1,
                                  color: secondaryColor,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    // La note du chauffeur sera affichée via le score de matching
                    Container(
                      padding: EdgeInsets.symmetric(
                        horizontal: sp,
                        vertical: sp * 0.5,
                      ),
                      decoration: BoxDecoration(
                        color: AppTheme.accentGold.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(br * 0.75),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.star,
                            size: iconSize - 6,
                            color: AppTheme.accentGold,
                          ),
                          SizedBox(width: sp * 0.5),
                          Text(
                            'Chauffeur vérifié',
                            style: GoogleFonts.inter(
                              fontSize: bodySize - 2,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.accentGold,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        )
        .animate()
        .fadeIn(duration: 400.ms)
        .slideY(begin: -0.2, end: 0, duration: 400.ms, curve: Curves.easeOut);
  }

  /// Distance réelle : en m si < 1 km, sinon en km.
  static String _formatDistance(double distanceKm) {
    if (distanceKm < 1.0) {
      final m = (distanceKm * 1000).round();
      return '$m m';
    }
    return '${distanceKm.toStringAsFixed(1)} km';
  }

  // ignore: unused_element
  Widget _buildOtherDriversList(List<DriverMatch> others) {
    if (others.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cardBg = isDark ? AppTheme.darkCard : Colors.white;
    final borderColor = isDark ? AppTheme.darkBorder : Colors.grey[200]!;
    final secondaryColor = isDark
        ? AppTheme.darkTextSecondary
        : Colors.grey[600]!;

    final hp = ResponsiveHelper.horizontalPadding(context);
    final sp = ResponsiveHelper.spacing(context);
    final br = ResponsiveHelper.borderRadius(context);
    final bodySize = ResponsiveHelper.bodyFontSize(context);
    final iconSize = ResponsiveHelper.iconSize(context);

    return Container(
      padding: EdgeInsets.all(hp * 1.1),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(br * 1.25),
        border: Border.all(color: borderColor),
        boxShadow: isDark ? null : ResponsiveHelper.cardShadows(context),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.people_outline,
                size: iconSize,
                color: AppTheme.primaryOrange,
              ),
              SizedBox(width: sp),
              Text(
                'Autres chauffeurs à proximité',
                style: GoogleFonts.inter(
                  fontSize: bodySize + 1,
                  fontWeight: FontWeight.w700,
                  color: theme.colorScheme.onSurface,
                ),
              ),
            ],
          ),
          SizedBox(height: sp),
          ...others.map((match) {
            return Padding(
              padding: EdgeInsets.only(bottom: sp),
              child: Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: AppTheme.primaryOrange.withOpacity(0.12),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.person,
                      size: 20,
                      color: AppTheme.primaryOrange,
                    ),
                  ),
                  SizedBox(width: sp),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${match.driver.firstName} ${match.driver.lastName}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          softWrap: false,
                          style: GoogleFonts.inter(
                            fontSize: bodySize,
                            fontWeight: FontWeight.w600,
                            color: theme.colorScheme.onSurface,
                          ),
                        ),
                        Row(
                          children: [
                            Text(
                              _formatDistance(match.distanceKm),
                              style: GoogleFonts.inter(
                                fontSize: bodySize - 2,
                                color: secondaryColor,
                              ),
                            ),
                            SizedBox(width: sp),
                            Text(
                              '${match.estimatedMinutes} min',
                              style: GoogleFonts.inter(
                                fontSize: bodySize - 2,
                                color: secondaryColor,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  ScoreBadge(score: match.matchScore, showPercentage: false),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _buildErrorState() {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final secondaryColor = isDark
        ? AppTheme.darkTextSecondary
        : Colors.grey[600]!;

    final hp = ResponsiveHelper.horizontalPadding(context);
    final sp = ResponsiveHelper.sectionSpacing(context);
    final titleSize = ResponsiveHelper.titleFontSize(context);
    final bodySize = ResponsiveHelper.bodyFontSize(context);
    final br = ResponsiveHelper.borderRadius(context);
    final iconSize = ResponsiveHelper.iconSize(context);

    final isMatchingFail = _isMatchingFailure;

    return Center(
      child: SingleChildScrollView(
        padding: EdgeInsets.all(hp * 1.5),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: EdgeInsets.all(sp),
              decoration: BoxDecoration(
                color: isMatchingFail
                    ? AppTheme.primaryOrange.withOpacity(0.12)
                    : AppTheme.errorRed.withOpacity(0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(
                isMatchingFail ? Icons.search_off_rounded : Icons.error_outline,
                size: iconSize * 2.5,
                color: isMatchingFail
                    ? AppTheme.primaryOrange
                    : AppTheme.errorRed,
              ),
            ),
            SizedBox(height: sp),
            Text(
              isMatchingFail
                  ? 'Aucun chauffeur disponible'
                  : 'Erreur de publication',
              style: GoogleFonts.inter(
                fontSize: titleSize,
                fontWeight: FontWeight.w700,
                color: theme.colorScheme.onSurface,
              ),
            ),
            SizedBox(height: ResponsiveHelper.spacing(context)),
            Text(
              _error ?? 'Une erreur est survenue',
              style: GoogleFonts.inter(
                fontSize: bodySize,
                color: secondaryColor,
              ),
              textAlign: TextAlign.center,
            ),
            if (isMatchingFail) ...[
              SizedBox(height: sp * 1.2),
              _buildCallDrebaBubble(),
              SizedBox(height: sp),
            ] else
              SizedBox(height: sp),
            Semantics(
              button: true,
              label: 'Réessayer la recherche de chauffeur',
              child: ElevatedButton.icon(
                onPressed: _retry,
                icon: Icon(Icons.refresh, size: iconSize),
                label: const Text('Réessayer'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.primaryOrange,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(48, 48),
                  padding: EdgeInsets.symmetric(
                    horizontal: hp * 1.5,
                    vertical:
                        ResponsiveHelper.primaryButtonHeight(context) * 0.5,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(br),
                  ),
                ),
              ),
            ),
            SizedBox(height: sp * 0.5),
            OutlinedButton.icon(
              onPressed: _cancel,
              icon: Icon(Icons.close, size: iconSize),
              label: const Text('Annuler'),
              style: OutlinedButton.styleFrom(
                padding: EdgeInsets.symmetric(
                  horizontal: hp * 1.5,
                  vertical: ResponsiveHelper.primaryButtonHeight(context) * 0.5,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(br),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Bulle animée proposant d'appeler Dreba pour réserver par téléphone.
  Widget _buildCallDrebaBubble() {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cardBg = isDark ? AppTheme.darkCard : Colors.white;
    final borderColor = isDark
        ? AppTheme.darkBorder
        : AppTheme.primaryOrange.withOpacity(0.35);
    final secondaryColor = isDark
        ? AppTheme.darkTextSecondary
        : Colors.grey[700]!;

    final hp = ResponsiveHelper.horizontalPadding(context);
    final sp = ResponsiveHelper.spacing(context);
    final bodySize = ResponsiveHelper.bodyFontSize(context);
    final br = ResponsiveHelper.borderRadius(context);

    return Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: () async {
              HapticFeedbackHelper.light();
              final uri = Uri.parse('tel:$_drebaPhone');
              if (await canLaunchUrl(uri)) {
                await launchUrl(uri, mode: LaunchMode.externalApplication);
              }
            },
            borderRadius: BorderRadius.circular(br * 1.5),
            child: Container(
              padding: EdgeInsets.symmetric(
                horizontal: hp * 1.4,
                vertical: sp * 1.2,
              ),
              decoration: BoxDecoration(
                color: cardBg,
                borderRadius: BorderRadius.circular(br * 1.5),
                border: Border.all(color: borderColor, width: 1.5),
                boxShadow: [
                  BoxShadow(
                    color: AppTheme.primaryOrange.withOpacity(
                      isDark ? 0.15 : 0.12,
                    ),
                    blurRadius: 20,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: Row(
                children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 300),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppTheme.primaryOrange.withOpacity(0.14),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.phone_in_talk_rounded,
                      size: 28,
                      color: AppTheme.primaryOrange,
                    ),
                  ),
                  SizedBox(width: sp),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'Réserver par téléphone',
                          style: GoogleFonts.inter(
                            fontSize: bodySize + 1,
                            fontWeight: FontWeight.w700,
                            color: theme.colorScheme.onSurface,
                          ),
                        ),
                        SizedBox(height: 4),
                        Text(
                          'Appelez Dreba pour une réservation à l\'appel',
                          style: GoogleFonts.inter(
                            fontSize: bodySize - 1,
                            color: secondaryColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    Icons.arrow_forward_ios_rounded,
                    size: 16,
                    color: AppTheme.primaryOrange,
                  ),
                ],
              ),
            ),
          ),
        )
        .animate()
        .fadeIn(duration: 400.ms, curve: Curves.easeOut)
        .scale(
          begin: const Offset(0.92, 0.92),
          end: const Offset(1, 1),
          duration: 350.ms,
          curve: Curves.easeOut,
        )
        .then()
        .shimmer(
          duration: 1200.ms,
          color: AppTheme.primaryOrange.withOpacity(0.08),
        );
  }

  // Helper conservé pour réutilisation future (ex: résumé détaillé).
  // ignore: unused_element
  Widget _buildSummaryRow(IconData icon, String label, String value) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final secondaryColor = isDark
        ? AppTheme.darkTextSecondary
        : Colors.grey[600]!;

    final sp = ResponsiveHelper.spacing(context);
    final bodySize = ResponsiveHelper.bodyFontSize(context);
    final iconSize = ResponsiveHelper.iconSize(context);
    return Row(
      children: [
        Icon(icon, size: iconSize, color: secondaryColor),
        SizedBox(width: sp),
        Expanded(
          child: Text(
            label,
            style: GoogleFonts.inter(fontSize: bodySize, color: secondaryColor),
          ),
        ),
        Flexible(
          child: Text(
            value,
            style: GoogleFonts.inter(
              fontSize: bodySize,
              fontWeight: FontWeight.w600,
              color: theme.colorScheme.onSurface,
            ),
            textAlign: TextAlign.right,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }

  // Helper conservé pour cohérence avec d'autres pages de réservation.
  // ignore: unused_element
  String _getServiceTypeLabel(String? type) {
    switch (type?.toUpperCase()) {
      case 'VIP':
        return 'Taxi VIP';
      case 'STANDARD':
        return 'Taxi Standard';
      default:
        return 'Taxi Simple';
    }
  }
}
