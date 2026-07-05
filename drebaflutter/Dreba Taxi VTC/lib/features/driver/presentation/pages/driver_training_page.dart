import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../core/services/firestore_service.dart';
import '../../../../core/services/session_service.dart';
import '../../../../core/theme/app_theme.dart';

/// Formation courte chauffeur : annulation, GPS, politesse.
class DriverTrainingPage extends StatefulWidget {
  const DriverTrainingPage({super.key});

  @override
  State<DriverTrainingPage> createState() => _DriverTrainingPageState();
}

class _DriverTrainingPageState extends State<DriverTrainingPage> {
  final _pageController = PageController();
  int _page = 0;
  static const _total = 3;

  static const _modules = [
    (
      title: 'Annulations',
      icon: Icons.cancel_schedule_send_rounded,
      color: AppTheme.errorRed,
      bullets: [
        'N\'annulez qu\'en cas de force majeure (panne, urgence).',
        'Plus de 5 annulations = blocage temporaire du compte.',
        'Prévenez le client via l\'app si vous devez annuler.',
        'Une annulation tardive après acceptation impacte votre score.',
      ],
    ),
    (
      title: 'GPS & navigation',
      icon: Icons.navigation_rounded,
      color: AppTheme.primaryGreen,
      bullets: [
        'Gardez le GPS activé en mode en ligne et pendant la course.',
        'Utilisez la navigation Dreba intégrée pour suivre l\'itinéraire.',
        'Mettez à jour les étapes : en route → arrivé → départ.',
        'Un mauvais suivi GPS peut entraîner des litiges sur le prix.',
      ],
    ),
    (
      title: 'Politesse & service',
      icon: Icons.emoji_people_rounded,
      color: AppTheme.accentGold,
      bullets: [
        'Saluez le client et confirmez la destination avant de partir.',
        'Conduisez prudemment : le confort compte pour votre note.',
        'Ne demandez jamais de paiement hors application pour une course Dréba.',
        'Un client satisfait vous rebookera et améliore votre score.',
      ],
    ),
  ];

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _markCompleted() async {
    final driverId = await SessionService.getDriverId();
    if (driverId != null) {
      await FirestoreService().updateDriver(driverId, {
        'trainingCompletedAt': DateTime.now().toIso8601String(),
        'trainingVersion': 1,
      });
    }
    if (!mounted) return;
    context.pop();
  }

  @override
  Widget build(BuildContext context) {
    final module = _modules[_page];
    return Scaffold(
      appBar: AppBar(
        title: Text(
          'Formation chauffeur',
          style: GoogleFonts.poppins(fontWeight: FontWeight.w700),
        ),
        leading: IconButton(
          icon: const Icon(Icons.close),
          onPressed: () => context.pop(),
        ),
      ),
      body: Column(
        children: [
          LinearProgressIndicator(
            value: (_page + 1) / _total,
            backgroundColor: AppTheme.grey200,
            color: AppTheme.primaryOrange,
          ),
          Expanded(
            child: PageView.builder(
              controller: _pageController,
              itemCount: _total,
              onPageChanged: (i) => setState(() => _page = i),
              itemBuilder: (context, index) {
                final m = _modules[index];
                return Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(m.icon, size: 56, color: m.color),
                      const SizedBox(height: 16),
                      Text(
                        m.title,
                        style: GoogleFonts.poppins(
                          fontSize: 24,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 20),
                      ...m.bullets.map(
                        (b) => Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Icon(Icons.check_circle,
                                  size: 20, color: AppTheme.primaryGreen),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  b,
                                  style: GoogleFonts.poppins(
                                    fontSize: 15,
                                    height: 1.45,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () {
                  if (_page < _total - 1) {
                    _pageController.nextPage(
                      duration: const Duration(milliseconds: 300),
                      curve: Curves.easeOut,
                    );
                  } else {
                    _markCompleted();
                  }
                },
                style: FilledButton.styleFrom(
                  backgroundColor: AppTheme.primaryOrange,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                ),
                child: Text(
                  _page < _total - 1 ? 'Suivant' : 'Terminer la formation',
                  style: GoogleFonts.poppins(fontWeight: FontWeight.w700),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
