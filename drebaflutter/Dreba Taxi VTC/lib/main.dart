import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kDebugMode, debugPrint, kIsWeb;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:sentry_flutter/sentry_flutter.dart';

import 'core/config/firebase_initializer.dart';
import 'core/routing/app_router.dart';
import 'l10n/app_localizations.dart';
import 'core/theme/app_theme.dart';
import 'core/services/notification_service.dart';
import 'core/services/growth_config_service.dart';
import 'core/services/deep_link_service.dart';
import 'core/services/error_reporting_service.dart';
import 'core/providers/theme_provider.dart';
import 'package:intl/date_symbol_data_local.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Sentry (optionnel) : définir --dart-define=SENTRY_DSN=xxx en prod
  const sentryDsn = String.fromEnvironment('SENTRY_DSN', defaultValue: '');
  if (sentryDsn.isNotEmpty) {
    await SentryFlutter.init(
      (options) {
        options.dsn = sentryDsn;
        options.tracesSampleRate = 0.2;
        options.environment = kDebugMode ? 'development' : 'production';
      },
      appRunner: () => _runApp(),
    );
  } else {
    await _runApp();
  }
}

Future<void> _runApp() async {
  const sentryDsn = String.fromEnvironment('SENTRY_DSN', defaultValue: '');

  // Android edge-to-edge (mobile uniquement ; ignoré sur web).
  if (!kIsWeb) {
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      systemNavigationBarColor: Colors.transparent,
      systemNavigationBarDividerColor: Colors.transparent,
      systemNavigationBarContrastEnforced: false,
    ));
  }

  // Cache d'images optimisé : fluide sur téléphones peu performants
  PaintingBinding.instance.imageCache.maximumSize = 100;
  PaintingBinding.instance.imageCache.maximumSizeBytes =
      50 * 1024 * 1024; // 50 MB (cached_network_image bénéficie du cache)

  // Gérer les erreurs Flutter globales
  FlutterError.onError = (FlutterErrorDetails details) {
    if (sentryDsn.isNotEmpty) {
      Sentry.captureException(details.exception, stackTrace: details.stack);
    }
    ErrorReportingService.reportFlutterError(details);
    if (kDebugMode) {
      FlutterError.presentError(details);
    }
    final errorStr = details.exception.toString();
    if (errorStr.contains('FirebaseException') ||
        errorStr.contains('JavaScriptObject')) {
      if (kDebugMode) {
        debugPrint('Firebase error caught: ${details.exception}');
      }
      return;
    }
    FlutterError.presentError(details);
  };

  // Gérer les erreurs non capturées (crashes)
  PlatformDispatcher.instance.onError = (error, stack) {
    if (sentryDsn.isNotEmpty) {
      Sentry.captureException(error, stackTrace: stack);
    }
    ErrorReportingService.reportUncaughtError(error, stack);
    final errorStr = error.toString();
    if (errorStr.contains('FirebaseException') ||
        errorStr.contains('JavaScriptObject')) {
      if (kDebugMode) {
        debugPrint('Uncaught Firebase error: $error');
      }
      return true;
    }
    return false;
  };

  try {
    await initializeFirebaseApp();
  } catch (e) {
    debugPrint('Erreur initialisation Firebase: $e');
    if (!kIsWeb) rethrow;
  }

  // Initialize services
  try {
    await ErrorReportingService.initialize();
    await GrowthConfigService.initialize();
    await NotificationService.initialize(requestPermission: false);
    await DeepLinkService.initialize();
  } catch (e) {
    debugPrint('Warning: NotificationService initialization failed: $e');
  }
  await loadSavedTheme();

  // Formatage des dates en français uniquement.
  try {
    await initializeDateFormatting('fr', null);
  } catch (_) {}

  runApp(
    const ProviderScope(
      child: DrebaVTCApp(),
    ),
  );
}

class DrebaVTCApp extends ConsumerWidget {
  const DrebaVTCApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: themeModeNotifier,
      builder: (_, themeMode, __) {
        return MaterialApp.router(
          title: 'Taxi Dreba',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.lightTheme,
          darkTheme: AppTheme.darkTheme,
          themeMode: themeMode,
          locale: const Locale('fr'),
          supportedLocales: const [Locale('fr')],
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          builder: (context, child) {
            final data = MediaQuery.of(context);
            final scale = data.textScaler.scale(1.0).clamp(0.9, 1.45);
            return MediaQuery(
              data: data.copyWith(textScaler: TextScaler.linear(scale)),
              child: child ?? const SizedBox.shrink(),
            );
          },
          routerConfig: AppRouter.router,
        );
      },
    );
  }
}
