import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../constants/app_animations.dart';
import '../providers/session_provider.dart';
import 'route_observer.dart';
import '../services/session_service.dart';
import '../services/client_register_pending_service.dart';
import '../services/referral_pending_service.dart';
import '../services/account_identity_service.dart';
import '../../features/welcome/presentation/pages/welcome_page.dart';
import '../../core/utils/web_entry_route.dart' show kPublicEntryRoute;
import '../../features/onboarding/presentation/pages/onboarding_page.dart';
import '../../features/auth/presentation/pages/login_page.dart';
import '../../features/auth/presentation/pages/welcome_choice_page.dart';
import '../../features/auth/presentation/pages/client_login_page.dart';
import '../../features/auth/presentation/pages/client_register_page.dart';
import '../../features/auth/presentation/pages/client_register_finalize_page.dart';
import '../../features/auth/presentation/pages/client_otp_verification_page.dart';
import '../../features/auth/presentation/pages/driver_otp_verification_page.dart';
import '../../features/auth/domain/client_register_draft.dart';
import '../../features/auth/domain/driver_register_draft.dart';
import '../../features/auth/presentation/pages/driver_login_page.dart';
import '../../features/auth/presentation/pages/forgot_pin_page.dart';
import '../../features/auth/presentation/pages/auth_lock_page.dart';
import '../../features/auth/presentation/pages/email_login_page.dart';
import '../../features/auth/presentation/pages/email_register_page.dart';
import '../../features/auth/presentation/pages/link_existing_account_page.dart';
import '../../features/auth/presentation/pages/hello_page.dart';
import '../../features/reservation/presentation/pages/reservation_uber_flow_page.dart';
import '../../features/reservation/presentation/pages/booking_publication_page.dart';
import '../../features/client/presentation/pages/client_dashboard_page.dart';
import '../../features/client/presentation/pages/favorites_page.dart';
import '../../features/client/presentation/pages/active_ride_page.dart';
import '../../features/client/presentation/pages/client_driver_waiting_page.dart';
import '../../features/driver/presentation/pages/driver_dashboard_page.dart';
import '../../features/driver/presentation/pages/driver_register_page.dart';
import '../../features/contact/presentation/pages/contact_page.dart';
import '../../features/services/presentation/pages/services_page.dart';
import '../widgets/deferred_page_loader.dart';
import 'deferred/legal_lib.dart' deferred as legal_lib;
import 'deferred/support_bus_lib.dart' deferred as support_bus_lib;
import '../../features/settings/presentation/pages/settings_page.dart';
import '../../features/client/presentation/pages/client_profile_edit_page.dart';
import '../../features/driver/presentation/pages/driver_profile_edit_page.dart';
import '../../features/client/presentation/pages/client_recharge_page.dart';
import '../../features/client/presentation/pages/client_wallet_flux_page.dart';
import '../../features/client/presentation/pages/ride_track_page.dart';
import '../../features/client/presentation/pages/client_referral_page.dart';
import '../../features/admin/presentation/pages/admin_dashboard_page.dart';
import '../../features/driver/presentation/pages/driver_training_page.dart';
import '../../features/driver/presentation/pages/driver_settings_page.dart';
import '../../features/driver/presentation/pages/driver_recharge_page.dart';
import '../../features/driver/presentation/pages/driver_active_ride_page.dart';
import '../../features/transport/presentation/pages/bus_company_booking_page.dart';
import '../../core/models/transport_company_model.dart';
import '../../core/models/booking_model.dart';
import '../../core/models/client_model.dart';
import '../../core/services/saved_places_service.dart';
import '../../core/services/firestore_service.dart';
import '../../core/config/transport_companies_config.dart';
import '../../core/utils/booking_navigation_helper.dart';
import '../../core/utils/booking_publication_draft_store.dart';
import '../../core/utils/booking_route_guard.dart';
import '../../core/utils/client_session_helper.dart';
import '../../core/utils/profile_completion_helper.dart';
import '../../core/utils/web_async_guard.dart';

class AppRouter {
  static Future<String?> _routeForActiveClientBooking({
    String? clientPhoneE164,
    String? clientId,
  }) async {
    try {
      final booking = await FirestoreService().findActiveClientBooking(
        clientPhoneE164: clientPhoneE164,
        clientId: clientId,
      );
      final id = booking?.bookingId;
      if (id == null || id.isEmpty) return null;
      if (booking!.status == 'pending') return '/driver-selection/$id';
      if (booking.status == 'accepted' || booking.status == 'in_progress') {
        return BookingNavigationHelper.clientRouteForBooking(booking);
      }
    } catch (_) {}
    return null;
  }

  static Future<String?> _routeForActiveDriverBooking(String driverId) async {
    try {
      final booking = await FirestoreService().findActiveDriverBooking(driverId);
      final id = booking?.bookingId;
      if (id == null || id.isEmpty) return null;
      return '/driver-active-ride/$id';
    } catch (_) {}
    return null;
  }

  /// Capture ?ref=CODE (web) et redirige vers l'inscription si besoin.
  static Future<String?> _captureReferralQuery(GoRouterState state) async {
    final refCode = state.uri.queryParameters['ref']?.trim();
    if (refCode == null || refCode.isEmpty) return null;
    await ReferralPendingService.savePendingCode(refCode);
    final location = state.matchedLocation;
    if (location == '/welcome' ||
        location == '/welcome-choice' ||
        location == '/') {
      return '/client-register';
    }
    final qp = Map<String, String>.from(state.uri.queryParameters);
    qp.remove('ref');
    final cleaned = state.uri.replace(queryParameters: qp.isEmpty ? {} : qp);
    if (cleaned.toString() != state.uri.toString()) {
      return cleaned.toString();
    }
    return null;
  }

  /// Redirige vers le dashboard si une session client/chauffeur est active.
  static Future<String?> _redirectForExistingSession({
    required String debugPrefix,
  }) async {
    final hasClient = await SessionService.hasClientSession();
    final clientPhone = await SessionService.getClientPhoneE164();
    final driverId = await SessionService.getDriverId();
    final identity = AccountIdentityService();

    if (hasClient) {
      final clientId = await SessionService.getClientId();
      final client = await guardWebAsync(
        identity.resolveClientFromSession(
          clientId: clientId,
          phoneE164: clientPhone,
        ),
        debugLabel: 'resolveClientFromSession$debugPrefix',
      );
      if (client == null) {
        await SessionService.clearClientSession();
      } else {
        if (client.clientId != clientId ||
            (clientPhone == null &&
                ClientSessionHelper.phoneE164ForSession(client) != null)) {
          await SessionService.setClientSession(
            phoneE164: ClientSessionHelper.phoneE164ForSession(client),
            name: client.fullName,
            clientId: client.clientId,
          );
        }
        final activeRoute = await guardWebAsync(
          _routeForActiveClientBooking(
            clientPhoneE164: clientPhone,
            clientId: client.clientId,
          ),
          debugLabel: 'activeClientBooking$debugPrefix',
        );
        if (activeRoute != null) return activeRoute;
        if (!ProfileCompletionHelper.isClientAccountReady(client)) {
          if (!ProfileCompletionHelper.isClientProfileComplete(client)) {
            return '/client-profile-edit?required=1';
          }
          return '/client-profile-edit?required=1&setupPassword=1';
        }
        if (await ClientRegisterPendingService.isPendingFor(
          sessionPhoneE164: clientPhone,
          clientId: client.clientId,
        )) {
          return '/client-register-finalize';
        }
        return '/client-dashboard';
      }
    }

    if (driverId != null) {
      final driverPhone = await SessionService.getDriverPhoneE164();
      final driver = await guardWebAsync(
        identity.resolveDriverFromSession(
          driverId: driverId,
          phoneE164: driverPhone,
        ),
        debugLabel: 'resolveDriverFromSession$debugPrefix',
      );
      if (driver == null) {
        await SessionService.clearDriverSession();
      } else {
        if (driver.driverId != driverId) {
          await SessionService.setDriverSession(
            driverId: driver.driverId,
            phoneE164: driverPhone ?? '+227${driver.phone}',
            name: driver.fullName,
            serviceType: driver.serviceType,
          );
        }
        final activeRoute = await guardWebAsync(
          _routeForActiveDriverBooking(driver.driverId),
          debugLabel: 'activeDriverBooking$debugPrefix',
        );
        if (activeRoute != null) return activeRoute;
        if (!ProfileCompletionHelper.isDriverAccountReady(driver)) {
          if (!ProfileCompletionHelper.isDriverProfileComplete(driver)) {
            return '/driver-profile-edit?required=1';
          }
          return '/driver-profile-edit?required=1&setupPassword=1';
        }
        return '/driver-dashboard';
      }
    }
    return null;
  }

  /// Transition par glissement (slide) : la nouvelle page glisse depuis la droite
  /// et recouvre l’ancienne, sans crossfade ni flash de fond.
  static Page<void> _pageWithTransition(GoRouterState state, Widget child) {
    return CustomTransitionPage<void>(
      key: state.pageKey,
      child: child,
      transitionDuration: AppAnimations.navigationForward,
      reverseTransitionDuration: AppAnimations.navigationBack,
      transitionsBuilder: (context, animation, secondaryAnimation, child) {
        final offset = Tween<Offset>(
          begin: const Offset(1.0, 0.0),
          end: Offset.zero,
        ).animate(CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
        ));
        return SlideTransition(position: offset, child: child);
      },
    );
  }

  /// Transition par fondu : pour les pages modales (paramètres, contact, profil).
  static Page<void> _pageWithFadeTransition(GoRouterState state, Widget child) {
    return CustomTransitionPage<void>(
      key: state.pageKey,
      child: child,
      transitionDuration: AppAnimations.modalForward,
      reverseTransitionDuration: AppAnimations.modalBack,
      transitionsBuilder: (context, animation, secondaryAnimation, child) {
        return FadeTransition(
          opacity: CurvedAnimation(
            parent: animation,
            curve: AppAnimations.exitCurve,
          ),
          child: child,
        );
      },
    );
  }

  static TransportCompany? getTransportCompanyById(String id) =>
      TransportCompaniesConfig.getById(id);

  static final GoRouter router = GoRouter(
    initialLocation: kPublicEntryRoute,
    refreshListenable: sessionRefreshNotifier,
    redirect: (context, state) async {
      if (state.matchedLocation == '/') {
        return kPublicEntryRoute;
      }

      final referralRedirect = await _captureReferralQuery(state);
      if (referralRedirect != null) return referralRedirect;

      final rideGuard = await BookingRouteGuard.redirectForRidePath(
        path: state.matchedLocation,
        pathParameters: state.pathParameters,
      );
      if (rideGuard != null) return rideGuard;

      // /auth-lock : route dédiée (accès manuel uniquement, plus utilisé au démarrage)
      if (state.matchedLocation == '/auth-lock') {
        final hasClient = await SessionService.hasClientSession();
        final driverId = await SessionService.getDriverId();
        if (!hasClient && driverId == null) return kPublicEntryRoute;
      }

      // Session existante → dashboard (splash / choix profil).
      if (state.matchedLocation == '/welcome' ||
          state.matchedLocation == '/welcome-choice') {
        final sessionRoute = await _redirectForExistingSession(
          debugPrefix: state.matchedLocation,
        );
        if (sessionRoute != null) return sessionRoute;
      }

      // Garde-fou : profil incomplet → compléter avant d'accéder au dashboard
      if (state.matchedLocation == '/client-dashboard') {
        final clientId = await SessionService.getClientId();
        final clientPhone = await SessionService.getClientPhoneE164();
        if (await SessionService.hasClientSession()) {
          final activeRoute = await _routeForActiveClientBooking(
            clientPhoneE164: clientPhone,
            clientId: clientId,
          );
          if (activeRoute != null) return activeRoute;

          final phone8 = clientPhone
                  ?.replaceAll('+227', '')
                  .replaceAll(RegExp(r'\D'), '') ??
              '';
          Client? client;
          try {
            if (clientId != null && clientId.isNotEmpty) {
              client = await FirestoreService().getClient(clientId);
            }
            if (client == null && phone8.length >= 8) {
              client = await FirestoreService().getClient(phone8);
            }
            if (client != null &&
                !ProfileCompletionHelper.isClientAccountReady(client)) {
              if (!ProfileCompletionHelper.isClientProfileComplete(client)) {
                return '/client-profile-edit?required=1';
              }
              return '/client-profile-edit?required=1&setupPassword=1';
            }
          } catch (_) {}

          if (await ClientRegisterPendingService.isPendingFor(
            sessionPhoneE164: clientPhone,
            clientId: clientId,
          )) {
            return '/client-register-finalize';
          }
        }
      }
      if (state.matchedLocation == '/driver-dashboard') {
        final driverId = await SessionService.getDriverId();
        if (driverId != null) {
          final activeRoute = await _routeForActiveDriverBooking(driverId);
          if (activeRoute != null) return activeRoute;

          try {
            final driver = await FirestoreService().getDriver(driverId);
            if (driver != null &&
                !ProfileCompletionHelper.isDriverAccountReady(driver)) {
              if (!ProfileCompletionHelper.isDriverProfileComplete(driver)) {
                return '/driver-profile-edit?required=1';
              }
              return '/driver-profile-edit?required=1&setupPassword=1';
            }
          } catch (_) {}
        }
      }
      return null;
    },
    observers: [routeObserver],
    routes: [
      GoRoute(
        path: '/welcome',
        name: 'welcome',
        pageBuilder: (context, state) => MaterialPage<void>(
          key: state.pageKey,
          child: const WelcomePage(),
        ),
      ),
      GoRoute(
        path: '/onboarding',
        name: 'onboarding',
        pageBuilder: (context, state) =>
            AppRouter._pageWithTransition(state, const OnboardingPage()),
      ),
      GoRoute(
        path: '/welcome-choice',
        name: 'welcome-choice',
        pageBuilder: (context, state) =>
            AppRouter._pageWithTransition(state, const WelcomeChoicePage()),
      ),
      GoRoute(
        path: '/login',
        name: 'login',
        pageBuilder: (context, state) =>
            AppRouter._pageWithTransition(state, const LoginPage()),
      ),
      GoRoute(
        path: '/client-login',
        name: 'client-login',
        pageBuilder: (context, state) =>
            AppRouter._pageWithTransition(state, const ClientLoginPage()),
      ),
      GoRoute(
        path: '/client-register',
        name: 'client-register',
        pageBuilder: (context, state) {
          final phone = state.uri.queryParameters['phone'];
          return AppRouter._pageWithTransition(
            state,
            ClientRegisterPage(initialPhone: phone),
          );
        },
      ),
      GoRoute(
        path: '/referral/:code',
        name: 'referral-invite',
        redirect: (context, state) async {
          final code = state.pathParameters['code']?.trim() ?? '';
          if (code.isNotEmpty) {
            await ReferralPendingService.savePendingCode(code);
          }
          return '/client-register';
        },
      ),
      GoRoute(
        path: '/client-register-otp',
        name: 'client-register-otp',
        pageBuilder: (context, state) {
          final extra = state.extra;
          if (extra is! ClientRegisterOtpArgs) {
            return AppRouter._pageWithTransition(
              state,
              const ClientRegisterPage(),
            );
          }
          return AppRouter._pageWithTransition(
            state,
            ClientOtpVerificationPage(args: extra),
          );
        },
      ),
      GoRoute(
        path: '/client-register-finalize',
        name: 'client-register-finalize',
        redirect: (context, state) async {
          if (!await SessionService.hasClientSession()) {
            return '/client-login';
          }
          final phone = await SessionService.getClientPhoneE164();
          final id = await SessionService.getClientId();
          if (!await ClientRegisterPendingService.isPendingFor(
            sessionPhoneE164: phone,
            clientId: id,
          )) {
            return '/client-dashboard';
          }
          return null;
        },
        pageBuilder: (context, state) => AppRouter._pageWithTransition(
          state,
          const ClientRegisterFinalizePage(),
        ),
      ),
      GoRoute(
        path: '/driver-login',
        name: 'driver-login',
        pageBuilder: (context, state) =>
            AppRouter._pageWithTransition(state, const DriverLoginPage()),
      ),
      GoRoute(
        path: '/auth-lock',
        name: 'auth-lock',
        pageBuilder: (context, state) =>
            AppRouter._pageWithTransition(state, const AuthLockPage()),
      ),
      GoRoute(
        path: '/forgot-password',
        name: 'forgot-password',
        pageBuilder: (context, state) {
          final type = state.uri.queryParameters['type'] ?? 'client';
          final phone = state.uri.queryParameters['phone'] ?? '';
          return AppRouter._pageWithTransition(
            state,
            ForgotPinPage(
              accountType: type,
              initialPhone: phone.isNotEmpty ? phone : null,
            ),
          );
        },
      ),
      GoRoute(
        path: '/forgot-pin',
        name: 'forgot-pin',
        redirect: (context, state) {
          final q = state.uri.query;
          return q.isEmpty ? '/forgot-password' : '/forgot-password$q';
        },
      ),
      GoRoute(
        path: '/email-login',
        name: 'email-login',
        pageBuilder: (context, state) {
          final isClient = state.uri.queryParameters['client'] != 'false';
          return AppRouter._pageWithTransition(
            state,
            EmailLoginPage(isClient: isClient),
          );
        },
      ),
      GoRoute(
        path: '/email-register',
        name: 'email-register',
        pageBuilder: (context, state) {
          final isClient = state.uri.queryParameters['client'] != 'false';
          return AppRouter._pageWithTransition(
            state,
            EmailRegisterPage(isClient: isClient),
          );
        },
      ),
      GoRoute(
        path: '/link-existing-account',
        name: 'link-existing-account',
        pageBuilder: (context, state) {
          final isClient = state.uri.queryParameters['role'] != 'driver';
          return AppRouter._pageWithTransition(
            state,
            LinkExistingAccountPage(isClient: isClient),
          );
        },
      ),
      GoRoute(
        path: '/reservation',
        name: 'reservation',
        pageBuilder: (context, state) {
          dynamic place;
          bool asPickup = true;
          Map<String, dynamic>? initialPickup;
          Map<String, dynamic>? initialDestination;
          final extra = state.extra;
          if (extra is Map<String, dynamic>) {
            place = extra['place'];
            asPickup = extra['asPickup'] as bool? ?? true;
            initialPickup = extra['initialPickup'] as Map<String, dynamic>?;
            initialDestination =
                extra['initialDestination'] as Map<String, dynamic>?;
          }
          final savedPlace = place is SavedPlace ? place : null;
          return AppRouter._pageWithTransition(
            state,
            ReservationUberFlowPage(
              initialPlace: savedPlace,
              asPickup: asPickup,
              initialPickup: initialPickup,
              initialDestination: initialDestination,
            ),
          );
        },
      ),
      GoRoute(
        path: '/client-dashboard',
        name: 'client-dashboard',
        pageBuilder: (context, state) {
          final tab =
              int.tryParse(state.uri.queryParameters['tab'] ?? '0') ?? 0;
          final resetKey =
              int.tryParse(state.uri.queryParameters['reset'] ?? '0') ?? 0;
          return AppRouter._pageWithTransition(
            state,
            ClientDashboardPage(
              initialTabIndex: ClientDashboardPage.normalizeTabIndex(tab),
              reservationFlowKey: resetKey,
            ),
          );
        },
      ),
      GoRoute(
        path: '/driver-dashboard',
        name: 'driver-dashboard',
        pageBuilder: (context, state) {
          final tab =
              int.tryParse(state.uri.queryParameters['tab'] ?? '0') ?? 0;
          final financesSegment = int.tryParse(
                state.uri.queryParameters['financesSegment'] ?? '',
              ) ??
              DriverDashboardPage.financesSegmentFromLegacyTab(tab);
          return AppRouter._pageWithTransition(
            state,
            DriverDashboardPage(
              initialTabIndex: DriverDashboardPage.normalizeTabIndex(tab),
              initialFinancesSegment: financesSegment.clamp(0, 1),
            ),
          );
        },
      ),
      GoRoute(
        path: '/driver-register',
        name: 'driver-register',
        pageBuilder: (context, state) =>
            AppRouter._pageWithTransition(state, const DriverRegisterPage()),
      ),
      GoRoute(
        path: '/driver-register-otp',
        name: 'driver-register-otp',
        pageBuilder: (context, state) {
          final extra = state.extra;
          if (extra is! DriverRegisterOtpArgs) {
            return AppRouter._pageWithTransition(
              state,
              const DriverRegisterPage(),
            );
          }
          return AppRouter._pageWithTransition(
            state,
            DriverOtpVerificationPage(args: extra),
          );
        },
      ),
      GoRoute(
        path: '/hello/:accountType',
        name: 'hello',
        pageBuilder: (context, state) {
          final accountType = state.pathParameters['accountType']!;
          return AppRouter._pageWithTransition(
              state, HelloPage(accountType: accountType));
        },
      ),
      GoRoute(
        path: '/driver-selection/:bookingId',
        name: 'driver-selection',
        pageBuilder: (context, state) {
          final bookingId = state.pathParameters['bookingId']!;
          final autoNav = state.uri.queryParameters['autoNav'] == 'true';
          return AppRouter._pageWithTransition(
            state,
            BookingPublicationPage(
              existingBookingId: bookingId,
              autoNav: autoNav,
            ),
          );
        },
      ),
      GoRoute(
        path: '/driver-selection',
        name: 'driver-selection-draft',
        pageBuilder: (context, state) {
          final extra = state.extra;
          final draft = extra is Booking
              ? extra
              : BookingPublicationDraftStore.take();
          if (draft == null) {
            return AppRouter._pageWithTransition(
              state,
              const ReservationUberFlowPage(),
            );
          }
          return AppRouter._pageWithTransition(
            state,
            BookingPublicationPage(draftBooking: draft),
          );
        },
      ),
      GoRoute(
        path: '/favorites',
        name: 'favorites',
        pageBuilder: (context, state) =>
            AppRouter._pageWithTransition(state, const FavoritesPage()),
      ),
      GoRoute(
        path: '/waiting-driver/:bookingId',
        name: 'waiting-driver',
        pageBuilder: (context, state) {
          final bookingId = state.pathParameters['bookingId']!;
          return AppRouter._pageWithTransition(
            state,
            ClientDriverWaitingPage(bookingId: bookingId),
          );
        },
      ),
      GoRoute(
        path: '/track-ride/:bookingId',
        name: 'track-ride',
        pageBuilder: (context, state) {
          final bookingId = state.pathParameters['bookingId']!;
          final shareCode = state.uri.queryParameters['code'];
          return AppRouter._pageWithTransition(
            state,
            RideTrackPage(
              bookingId: bookingId,
              shareCode: shareCode,
            ),
          );
        },
      ),
      GoRoute(
        path: '/active-ride/:bookingId',
        name: 'active-ride',
        pageBuilder: (context, state) {
          final bookingId = state.pathParameters['bookingId']!;
          return AppRouter._pageWithTransition(
            state,
            ActiveRidePage(bookingId: bookingId),
          );
        },
      ),
      // Rétrocompatibilité anciennes URLs / notifications
      GoRoute(
        path: '/active-ride-legacy/:bookingId',
        redirect: (context, state) {
          final id = state.pathParameters['bookingId']!;
          return '/active-ride/$id';
        },
      ),
      GoRoute(
        path: '/driver-active-ride/:bookingId',
        name: 'driver-active-ride',
        pageBuilder: (context, state) {
          final bookingId = state.pathParameters['bookingId']!;
          return AppRouter._pageWithTransition(
            state,
            DriverActiveRidePage(bookingId: bookingId),
          );
        },
      ),
      GoRoute(
        path: '/privacy-policy',
        name: 'privacy-policy',
        pageBuilder: (context, state) => AppRouter._pageWithFadeTransition(
          state,
          DeferredPageLoader(
            loadLibrary: legal_lib.loadLibrary,
            builder: () => legal_lib.PrivacyPolicyPage(),
          ),
        ),
      ),
      GoRoute(
        path: '/terms',
        name: 'terms',
        pageBuilder: (context, state) => AppRouter._pageWithFadeTransition(
          state,
          DeferredPageLoader(
            loadLibrary: legal_lib.loadLibrary,
            builder: () => legal_lib.TermsPage(),
          ),
        ),
      ),
      GoRoute(
        path: '/legal-notice',
        name: 'legal-notice',
        pageBuilder: (context, state) => AppRouter._pageWithFadeTransition(
          state,
          DeferredPageLoader(
            loadLibrary: legal_lib.loadLibrary,
            builder: () => legal_lib.LegalNoticePage(),
          ),
        ),
      ),
      GoRoute(
        path: '/contact',
        name: 'contact',
        pageBuilder: (context, state) =>
            AppRouter._pageWithFadeTransition(state, const ContactPage()),
      ),
      GoRoute(
        path: '/support',
        name: 'support',
        pageBuilder: (context, state) => AppRouter._pageWithFadeTransition(
          state,
          DeferredPageLoader(
            loadLibrary: support_bus_lib.loadLibrary,
            builder: () => support_bus_lib.SupportChatPage(),
          ),
        ),
      ),
      GoRoute(
        path: '/services',
        name: 'services',
        pageBuilder: (context, state) =>
            AppRouter._pageWithTransition(state, const ServicesPage()),
      ),
      GoRoute(
        path: '/settings',
        name: 'settings',
        pageBuilder: (context, state) =>
            AppRouter._pageWithFadeTransition(state, const SettingsPage()),
      ),
      GoRoute(
        path: '/client-profile-edit',
        name: 'client-profile-edit',
        pageBuilder: (context, state) => AppRouter._pageWithFadeTransition(
            state,
            ClientProfileEditPage(
              requiredCompletion: state.uri.queryParameters['required'] == '1',
              setupPassword: state.uri.queryParameters['setupPassword'] == '1',
            )),
      ),
      GoRoute(
        path: '/driver-profile-edit',
        name: 'driver-profile-edit',
        pageBuilder: (context, state) => AppRouter._pageWithTransition(
            state,
            DriverProfileEditPage(
              requiredCompletion: state.uri.queryParameters['required'] == '1',
              setupPassword: state.uri.queryParameters['setupPassword'] == '1',
            )),
      ),
      GoRoute(
        path: '/driver-wallet-details',
        name: 'driver-wallet-details',
        redirect: (context, state) =>
            '/driver-dashboard?tab=2&financesSegment=1',
      ),
      GoRoute(
        path: '/driver-recharge',
        name: 'driver-recharge',
        pageBuilder: (context, state) {
          final qp = state.uri.queryParameters;
          return AppRouter._pageWithTransition(
            state,
            DriverRechargePage(
              bannerReason: qp['reason'],
              shortfallAmount: double.tryParse(qp['shortfall'] ?? ''),
              requiredCommission: double.tryParse(qp['required'] ?? ''),
            ),
          );
        },
      ),
      GoRoute(
        path: '/client-recharge',
        name: 'client-recharge',
        pageBuilder: (context, state) =>
            AppRouter._pageWithTransition(state, const ClientRechargePage()),
      ),
      GoRoute(
        path: '/client-wallet-flux',
        name: 'client-wallet-flux',
        pageBuilder: (context, state) =>
            AppRouter._pageWithTransition(state, const ClientWalletFluxPage()),
      ),
      GoRoute(
        path: '/client-referral',
        name: 'client-referral',
        pageBuilder: (context, state) =>
            AppRouter._pageWithTransition(state, const ClientReferralPage()),
      ),
      GoRoute(
        path: '/admin-dashboard',
        name: 'admin-dashboard',
        pageBuilder: (context, state) =>
            AppRouter._pageWithTransition(state, const AdminDashboardPage()),
      ),
      GoRoute(
        path: '/driver-training',
        name: 'driver-training',
        pageBuilder: (context, state) =>
            AppRouter._pageWithTransition(state, const DriverTrainingPage()),
      ),
      GoRoute(
        path: '/driver-settings',
        name: 'driver-settings',
        pageBuilder: (context, state) => AppRouter._pageWithFadeTransition(
            state, const DriverSettingsPage()),
      ),
      GoRoute(
        path: '/bus-booking/:companyId',
        name: 'bus-booking',
        pageBuilder: (context, state) {
          final companyId = state.pathParameters['companyId']!;
          final company = getTransportCompanyById(companyId);
          if (company == null) {
            return AppRouter._pageWithTransition(state, const WelcomePage());
          }
          return AppRouter._pageWithTransition(
            state,
            DeferredPageLoader(
              loadLibrary: support_bus_lib.loadLibrary,
              builder: () => support_bus_lib.BusBookingPage(company: company),
            ),
          );
        },
      ),
      // Formulaire in-app pour compagnies Firestore sans ticketFormUrl (profil bus admin).
      GoRoute(
        path: '/bus-booking-form/:companyId',
        name: 'bus-booking-form',
        pageBuilder: (context, state) {
          final companyId = state.pathParameters['companyId']!;
          return AppRouter._pageWithTransition(
            state,
            BusCompanyBookingPage(companyId: companyId),
          );
        },
      ),
    ],
  );
}
