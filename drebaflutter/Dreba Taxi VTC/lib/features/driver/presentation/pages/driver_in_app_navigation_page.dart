import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' as maps;
import 'package:google_navigation_flutter/google_navigation_flutter.dart' as nav;

import '../../../../core/services/app_analytics_service.dart';
import '../../../../core/services/dreba_navigation_service.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/driver/navigation_app_picker_sheet.dart';

/// Navigation turn-by-turn intégrée pour le chauffeur (alignement Uber).
class DriverInAppNavigationPage extends StatefulWidget {
  final maps.LatLng target;
  final String destinationLabel;
  final String? bookingId;
  final maps.LatLng? origin;

  const DriverInAppNavigationPage({
    super.key,
    required this.target,
    required this.destinationLabel,
    this.bookingId,
    this.origin,
  });

  @override
  State<DriverInAppNavigationPage> createState() =>
      _DriverInAppNavigationPageState();
}

class _DriverInAppNavigationPageState extends State<DriverInAppNavigationPage> {
  nav.GoogleNavigationViewController? _viewController;
  bool _sessionReady = false;
  bool _guidanceStarted = false;
  bool _isStarting = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    AppAnalyticsService.logScreenView('driver_in_app_navigation');
    _bootstrap();
  }

  Future<void> _bootstrap() async {
    setState(() {
      _isStarting = true;
      _errorMessage = null;
    });

    final prepare = await DrebaNavigationService.prepareSession();
    if (!mounted) return;

    if (prepare != DrebaNavigationPrepareResult.ready) {
      setState(() {
        _isStarting = false;
        _errorMessage = DrebaNavigationService.messageForPrepareResult(prepare);
      });
      return;
    }

    setState(() {
      _sessionReady = true;
      _isStarting = false;
    });
  }

  Future<void> _startGuidance() async {
    if (_viewController == null || _isStarting) return;

    setState(() {
      _isStarting = true;
      _errorMessage = null;
    });

    final result = await DrebaNavigationService.startGuidanceTo(
      target: widget.target,
      title: widget.destinationLabel,
      viewController: _viewController,
    );

    if (!mounted) return;

    if (result.isSuccess) {
      await AppAnalyticsService.instance.logEvent(
        name: 'driver_in_app_navigation_started',
        parameters: {
          if (widget.bookingId != null) 'booking_id': widget.bookingId!,
        },
      );
      setState(() {
        _guidanceStarted = true;
        _isStarting = false;
      });
      return;
    }

    final message = result.routeStatus != null
        ? DrebaNavigationService.messageForRouteStatus(result.routeStatus!)
        : DrebaNavigationService.messageForPrepareResult(result.prepareResult);

    await AppAnalyticsService.instance.logEvent(
      name: 'driver_in_app_navigation_failed',
      parameters: {
        if (widget.bookingId != null) 'booking_id': widget.bookingId!,
        'reason': message,
      },
    );

    setState(() {
      _isStarting = false;
      _errorMessage = message;
    });
  }

  Future<void> _onViewCreated(nav.GoogleNavigationViewController controller) async {
    _viewController = controller;
    await controller.setMyLocationEnabled(true);
    if (!mounted) return;
    await _startGuidance();
  }

  Future<void> _openExternalNavigation() async {
    // Escape hatch : même sur Android si la nav in-app échoue.
    await showExternalNavigationPicker(
      context,
      target: widget.target,
      origin: widget.origin,
    );
  }

  Future<void> _close() async {
    await DrebaNavigationService.stopGuidance(cleanupSession: true);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  void dispose() {
    DrebaNavigationService.stopGuidance(cleanupSession: true);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final topPadding = MediaQuery.of(context).padding.top;
    final allowExternal =
        DrebaNavigationService.allowsExternalNavigationFallback;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _close();
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        body: Stack(
          children: [
            if (_sessionReady)
              Positioned.fill(
                child: nav.GoogleMapsNavigationView(
                  onViewCreated: _onViewCreated,
                  initialNavigationUIEnabledPreference:
                      nav.NavigationUIEnabledPreference.automatic,
                  initialForceNightMode: nav.NavigationForceNightMode.auto,
                ),
              )
            else
              const Center(
                child: CircularProgressIndicator(color: AppTheme.accentGold),
              ),
            Positioned(
              top: topPadding + 8,
              left: 12,
              right: 12,
              child: _buildTopBar(context, allowExternal: allowExternal),
            ),
            if (_isStarting)
              const Positioned(
                left: 0,
                right: 0,
                bottom: 120,
                child: Center(
                  child: Card(
                    child: Padding(
                      padding: EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                          SizedBox(width: 12),
                          Text('Calcul de l\'itinéraire…'),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            if (_errorMessage != null)
              Positioned(
                left: 16,
                right: 16,
                bottom: 32,
                child: _buildErrorCard(context, allowExternal: allowExternal),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildTopBar(BuildContext context, {required bool allowExternal}) {
    final showExternal = allowExternal || _errorMessage != null;
    return Material(
      elevation: 4,
      borderRadius: BorderRadius.circular(14),
      color: Colors.white,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        child: Row(
          children: [
            IconButton(
              tooltip: 'Fermer la navigation',
              onPressed: _close,
              icon: const Icon(Icons.close),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _guidanceStarted ? 'Navigation en cours' : 'Navigation Dreba',
                    style: GoogleFonts.poppins(
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                    ),
                  ),
                  Text(
                    widget.destinationLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.poppins(
                      fontSize: 12,
                      color: AppTheme.grey600,
                    ),
                  ),
                ],
              ),
            ),
            if (showExternal)
              IconButton(
                tooltip: 'Autre application',
                onPressed: _openExternalNavigation,
                icon: const Icon(Icons.open_in_new),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildErrorCard(BuildContext context, {required bool allowExternal}) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              _errorMessage!,
              style: GoogleFonts.poppins(fontSize: 13),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: _isStarting
                        ? null
                        : () {
                            if (_sessionReady) {
                              _startGuidance();
                            } else {
                              _bootstrap();
                            }
                          },
                    child: const Text('Réessayer'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: FilledButton(
                    onPressed: _openExternalNavigation,
                    style: FilledButton.styleFrom(
                      backgroundColor: AppTheme.accentGold,
                    ),
                    child: const Text('Maps / Waze'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
