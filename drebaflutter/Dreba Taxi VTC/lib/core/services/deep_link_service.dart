import 'package:flutter/foundation.dart' show kIsWeb, debugPrint;
import 'package:app_links/app_links.dart';
import '../utils/booking_navigation_helper.dart';
import '../routing/app_router.dart';
import 'referral_pending_service.dart';
import 'session_service.dart';

/// Gère les deep links : ouvrir l'app sur une course, un reçu ou la salle d'attente.
/// - dreba://dreba.vtc/ride/{bookingId} → course active (client ou chauffeur selon session)
/// - dreba://dreba.vtc/track/{bookingId}?code=XXX → suivi public (tiers / proche)
/// - dreba://dreba.vtc/booking/{bookingId} → salle d'attente / matching
/// - dreba://dreba.vtc/referral/{code} → code parrain en attente → inscription
/// - dreba://dreba.vtc/receipt?type=recharge|transaction&id=xxx → recharge/portefeuille (optionnel)
class DeepLinkService {
  static final AppLinks _appLinks = AppLinks();

  static Future<void> initialize() async {
    if (kIsWeb) return;
    try {
      final uri = await _appLinks.getInitialLink();
      if (uri != null) await _handleDeepLink(uri);
      _appLinks.uriLinkStream.listen((u) => _handleDeepLink(u));
    } catch (e) {
      debugPrint('DeepLinkService init error: $e');
    }
  }

  static Future<void> _handleDeepLink(Uri uri) async {
    try {
      final path = uri.path;
      final segments = path.split('/').where((s) => s.isNotEmpty).toList();
      if (segments.isEmpty) return;

      final kind = segments[0].toLowerCase();
      final id = segments.length > 1 ? segments[1].trim() : null;

      if (kind == 'receipt') {
        final type = uri.queryParameters['type']?.toLowerCase();
        final receiptId = uri.queryParameters['id'] ?? id ?? '';
        if (receiptId.isEmpty) return;
        if (type == 'recharge') {
          final driverId = await SessionService.getDriverId();
          final clientPhone = await SessionService.getClientPhoneE164();
          if (driverId != null) {
            AppRouter.router.go('/driver-recharge');
          } else if (clientPhone != null) {
            AppRouter.router.go('/client-recharge');
          } else {
            AppRouter.router.go('/welcome');
          }
        } else if (type == 'transaction') {
          AppRouter.router.go('/driver-dashboard?tab=2&financesSegment=1');
        } else {
          AppRouter.router.go('/client-recharge');
        }
        return;
      }

      if (id == null || id.isEmpty) return;

      if (kind == 'track') {
        final code = uri.queryParameters['code']?.trim();
        final q = (code != null && code.isNotEmpty) ? '?code=$code' : '';
        AppRouter.router.go('/track-ride/$id$q');
        return;
      }

      if (kind == 'ride') {
        final driverId = await SessionService.getDriverId();
        final clientPhone = await SessionService.getClientPhoneE164();
        final clientId = await SessionService.getClientId();
        if (driverId != null) {
          AppRouter.router.go('/driver-active-ride/$id');
        } else if (clientPhone != null || clientId != null) {
          final route =
              await BookingNavigationHelper.clientRouteForBookingId(id);
          AppRouter.router.go(route);
        } else {
          final code = uri.queryParameters['code']?.trim();
          final q = (code != null && code.isNotEmpty) ? '?code=$code' : '';
          AppRouter.router.go('/track-ride/$id$q');
        }
        return;
      }

      if (kind == 'booking') {
        final code = uri.queryParameters['code']?.trim();
        if (code != null && code.isNotEmpty) {
          AppRouter.router.go('/track-ride/$id?code=$code');
        } else {
          AppRouter.router.go('/driver-selection/$id');
        }
        return;
      }

      if (kind == 'referral') {
        final referralCode = id ?? uri.queryParameters['code'] ?? '';
        if (referralCode.trim().isEmpty) return;
        await ReferralPendingService.savePendingCode(referralCode);
        AppRouter.router.go('/client-register');
        return;
      }
    } catch (e) {
      debugPrint('DeepLinkService handle error: $e');
    }
  }

  /// Lien « Suivre ma course » (partage client — propriétaire de session)
  static String getRideDeepLink(String bookingId) =>
      'dreba://dreba.vtc/ride/$bookingId';

  /// Lien suivi public pour un tiers (code obligatoire)
  static String getTrackDeepLink({
    required String bookingId,
    required String shareCode,
  }) =>
      'dreba://dreba.vtc/track/$bookingId?code=$shareCode';

  static String getBookingDeepLink(String bookingId) =>
      'dreba://dreba.vtc/booking/$bookingId';

  /// Lien vers reçu (recharge ou transaction)
  static String getReceiptDeepLink({required String type, required String id}) =>
      'dreba://dreba.vtc/receipt?type=$type&id=$id';

  /// Lien parrainage (ouvre l'inscription avec code en attente).
  static String getReferralDeepLink(String referralCode) =>
      'dreba://dreba.vtc/referral/${referralCode.trim().toUpperCase()}';

  /// Lien web partageable (?ref= sur la PWA).
  static String getReferralWebLink(String referralCode) {
    final code = referralCode.trim().toUpperCase();
    if (kIsWeb) {
      final base = Uri.base.origin;
      return '$base/?ref=$code';
    }
    return 'https://app.dreba.ne/?ref=$code';
  }
}
