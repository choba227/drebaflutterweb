/// Route publique par défaut (splash) lorsqu'une garde renvoie hors parcours.
///
/// Important : ne pas rediriger les routes auth (login, onboarding, etc.)
/// depuis [BookingRouteGuard] — voir le test `booking_route_guard_test.dart`.
const String kPublicEntryRoute = '/welcome';

String publicEntryRoute() => kPublicEntryRoute;
