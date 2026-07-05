import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' as maps;
import 'package:google_navigation_flutter/google_navigation_flutter.dart' as nav;

/// Résultat de préparation de la session Google Navigation SDK.
enum DrebaNavigationPrepareResult {
  ready,
  unsupportedPlatform,
  locationServiceDisabled,
  locationPermissionDenied,
  termsDeclined,
}

/// Résultat du démarrage du guidage turn-by-turn.
class DrebaNavigationStartResult {
  const DrebaNavigationStartResult({
    required this.prepareResult,
    this.routeStatus,
    this.started = false,
  });

  final DrebaNavigationPrepareResult prepareResult;
  final nav.NavigationRouteStatus? routeStatus;
  final bool started;

  bool get isSuccess => started;
}

/// Wrapper autour du Google Navigation SDK pour le guidage chauffeur (type Uber).
class DrebaNavigationService {
  DrebaNavigationService._();

  static const _termsTitle = 'Navigation Dreba';
  static const _termsCompany = 'Taxi Dreba';

  static bool _sessionInitialized = false;

  static bool get sessionInitialized => _sessionInitialized;

  /// Sur Android, la navigation intégrée Dreba est obligatoire (pas de repli Maps/Waze).
  static bool get allowsExternalNavigationFallback {
    if (kIsWeb) return true;
    return defaultTargetPlatform != TargetPlatform.android;
  }

  /// Disponible uniquement sur Android et iOS (pas web/desktop).
  static bool get isPlatformSupported {
    if (kIsWeb) return false;
    return defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS;
  }

  static nav.LatLng _toNavLatLng(maps.LatLng point) {
    return nav.LatLng(latitude: point.latitude, longitude: point.longitude);
  }

  /// Vérifie permissions, CGU Google et initialise la session si besoin.
  static Future<DrebaNavigationPrepareResult> prepareSession() async {
    if (!isPlatformSupported) {
      return DrebaNavigationPrepareResult.unsupportedPlatform;
    }

    final serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      return DrebaNavigationPrepareResult.locationServiceDisabled;
    }

    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      return DrebaNavigationPrepareResult.locationPermissionDenied;
    }

    if (!await nav.GoogleMapsNavigator.areTermsAccepted()) {
      await nav.GoogleMapsNavigator.showTermsAndConditionsDialog(
        _termsTitle,
        _termsCompany,
      );
      if (!await nav.GoogleMapsNavigator.areTermsAccepted()) {
        return DrebaNavigationPrepareResult.termsDeclined;
      }
    }

    if (!_sessionInitialized) {
      await nav.GoogleMapsNavigator.initializeNavigationSession(
        taskRemovedBehavior: nav.TaskRemovedBehavior.continueService,
      );
      _sessionInitialized = true;
    }

    return DrebaNavigationPrepareResult.ready;
  }

  /// Démarre le guidage vers [target] avec vue 3D inclinée.
  static Future<DrebaNavigationStartResult> startGuidanceTo({
    required maps.LatLng target,
    String? title,
    nav.GoogleNavigationViewController? viewController,
  }) async {
    final prepare = await prepareSession();
    if (prepare != DrebaNavigationPrepareResult.ready) {
      return DrebaNavigationStartResult(prepareResult: prepare);
    }

    final destinations = nav.Destinations(
      waypoints: [
        nav.NavigationWaypoint.withLatLngTarget(
          title: title ?? 'Destination',
          target: _toNavLatLng(target),
        ),
      ],
      displayOptions: nav.NavigationDisplayOptions(
        showDestinationMarkers: true,
      ),
    );

    final status = await nav.GoogleMapsNavigator.setDestinations(destinations);
    if (status != nav.NavigationRouteStatus.statusOk) {
      return DrebaNavigationStartResult(
        prepareResult: prepare,
        routeStatus: status,
      );
    }

    await nav.GoogleMapsNavigator.startGuidance();
    await viewController?.setMyLocationEnabled(true);
    await viewController?.followMyLocation(nav.CameraPerspective.tilted);

    return DrebaNavigationStartResult(
      prepareResult: prepare,
      routeStatus: status,
      started: true,
    );
  }

  /// Met à jour la destination (ex. passage pickup → destination).
  static Future<nav.NavigationRouteStatus> updateDestination({
    required maps.LatLng target,
    String? title,
  }) async {
    final destinations = nav.Destinations(
      waypoints: [
        nav.NavigationWaypoint.withLatLngTarget(
          title: title ?? 'Destination',
          target: _toNavLatLng(target),
        ),
      ],
      displayOptions: nav.NavigationDisplayOptions(
        showDestinationMarkers: true,
      ),
    );
    return nav.GoogleMapsNavigator.setDestinations(destinations);
  }

  static Future<void> stopGuidance({bool cleanupSession = false}) async {
    try {
      await nav.GoogleMapsNavigator.stopGuidance();
    } on nav.SessionNotInitializedException {
      // Session non initialisée — rien à arrêter.
    }

    if (cleanupSession && _sessionInitialized) {
      try {
        await nav.GoogleMapsNavigator.cleanup();
      } on nav.SessionNotInitializedException {
        // Ignorer.
      }
      _sessionInitialized = false;
    }
  }

  static String messageForPrepareResult(DrebaNavigationPrepareResult result) {
    switch (result) {
      case DrebaNavigationPrepareResult.ready:
        return 'Navigation prête.';
      case DrebaNavigationPrepareResult.unsupportedPlatform:
        return 'Navigation intégrée indisponible sur cette plateforme.';
      case DrebaNavigationPrepareResult.locationServiceDisabled:
        return 'Activez la localisation pour utiliser la navigation.';
      case DrebaNavigationPrepareResult.locationPermissionDenied:
        return 'Autorisez l\'accès à la position pour la navigation.';
      case DrebaNavigationPrepareResult.termsDeclined:
        return 'Acceptez les conditions Google pour la navigation.';
    }
  }

  static String messageForRouteStatus(nav.NavigationRouteStatus status) {
    switch (status) {
      case nav.NavigationRouteStatus.statusOk:
        return 'Itinéraire calculé.';
      case nav.NavigationRouteStatus.locationUnavailable:
        return 'Position GPS indisponible. Réessayez dans quelques secondes.';
      case nav.NavigationRouteStatus.routeNotFound:
        return 'Aucun itinéraire trouvé vers cette destination.';
      case nav.NavigationRouteStatus.networkError:
        return 'Erreur réseau lors du calcul d\'itinéraire.';
      case nav.NavigationRouteStatus.quotaExceeded:
        return 'Quota navigation dépassé. Réessayez plus tard.';
      case nav.NavigationRouteStatus.internalError:
        return 'Erreur interne de navigation. Réessayez.';
      default:
        return 'Impossible de démarrer la navigation ($status).';
    }
  }
}
