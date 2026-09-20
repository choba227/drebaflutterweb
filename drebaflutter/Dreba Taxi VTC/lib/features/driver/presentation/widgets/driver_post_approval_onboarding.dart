import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../core/services/firestore_service.dart';
import '../../../../core/theme/app_theme.dart';

/// Onboarding chauffeur après approbation admin (wallet, commission, 1ère course).
class DriverPostApprovalOnboarding extends StatefulWidget {
  const DriverPostApprovalOnboarding({
    super.key,
    required this.driverId,
    required this.driverName,
    required this.onCompleted,
  });

  final String driverId;
  final String driverName;
  final VoidCallback onCompleted;

  @override
  State<DriverPostApprovalOnboarding> createState() =>
      _DriverPostApprovalOnboardingState();
}

class _DriverPostApprovalOnboardingState
    extends State<DriverPostApprovalOnboarding> {
  final _pageController = PageController();
  int _step = 0;
  bool _isSaving = false;

  static const _steps = [
    (
      title: 'Bienvenue sur Dréba VTC',
      body:
          'Votre compte chauffeur est approuvé. Quelques minutes pour bien démarrer.',
      icon: Icons.celebration_rounded,
    ),
    (
      title: 'Portefeuille crédit',
      body:
          'Chaque course acceptée prélève une commission sur votre solde crédit '
          '(15 % Simple/Standard, 20 % VIP). '
          'Rechargez via NITA, AMANA ou codes promo avant d\'accepter des courses.',
      icon: Icons.account_balance_wallet_outlined,
    ),
    (
      title: 'Commission transparente',
      body:
          'Le client paie le prix affiché à la réservation (prix verrouillé). '
          'Vous recevez 85 % (Simple/Standard) ou 80 % (VIP) du montant course '
          'après déduction automatique.',
      icon: Icons.percent_rounded,
    ),
    (
      title: 'Votre 1ère course',
      body:
          '1. Passez en ligne\n2. Acceptez une demande proche\n3. « Je suis arrivé » au pickup\n'
          '4. Démarrez la course\n5. Encaissez (cash ou mobile money)',
      icon: Icons.directions_car_rounded,
    ),
  ];

  Future<void> _finish({bool openTraining = false}) async {
    if (_isSaving) return;
    setState(() => _isSaving = true);
    try {
      await FirestoreService().updateDriver(widget.driverId, {
        'postApprovalOnboardingCompleted': true,
        'postApprovalOnboardingCompletedAt': DateTime.now().toIso8601String(),
      });
      if (!mounted) return;
      widget.onCompleted();
      if (openTraining) {
        // Laisse l’overlay se retirer avant d’ouvrir la formation.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (context.mounted) context.push('/driver-training');
        });
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Theme.of(context).scaffoldBackgroundColor,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            children: [
              Text(
                'Bonjour ${widget.driverName}',
                style: GoogleFonts.poppins(
                  fontSize: 14,
                  color: AppTheme.grey600,
                ),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: PageView.builder(
                  controller: _pageController,
                  itemCount: _steps.length,
                  onPageChanged: (i) => setState(() => _step = i),
                  itemBuilder: (context, index) {
                    final s = _steps[index];
                    return Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(s.icon, size: 72, color: AppTheme.primaryGreen),
                        const SizedBox(height: 24),
                        Text(
                          s.title,
                          textAlign: TextAlign.center,
                          style: GoogleFonts.poppins(
                            fontSize: 22,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          s.body,
                          textAlign: TextAlign.center,
                          style: GoogleFonts.poppins(
                            fontSize: 15,
                            height: 1.55,
                            color: AppTheme.grey700,
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(
                  _steps.length,
                  (i) => Container(
                    width: 8,
                    height: 8,
                    margin: const EdgeInsets.symmetric(horizontal: 4),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: i == _step
                          ? AppTheme.primaryGreen
                          : AppTheme.grey300,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _isSaving
                      ? null
                      : () {
                          if (_step < _steps.length - 1) {
                            _pageController.nextPage(
                              duration: const Duration(milliseconds: 280),
                              curve: Curves.easeOut,
                            );
                          } else {
                            _finish();
                          }
                        },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.primaryGreen,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                  child: Text(
                    _step < _steps.length - 1
                        ? 'Suivant'
                        : 'Commencer à conduire',
                    style: GoogleFonts.poppins(fontWeight: FontWeight.w600),
                  ),
                ),
              ),
              if (_step == _steps.length - 1)
                TextButton(
                  onPressed:
                      _isSaving ? null : () => _finish(openTraining: true),
                  child: Text(
                    'Voir la formation',
                    style: GoogleFonts.poppins(fontWeight: FontWeight.w600),
                  ),
                )
              else if (_step > 0)
                TextButton(
                  onPressed: _isSaving ? null : _finish,
                  child: const Text('Passer'),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
