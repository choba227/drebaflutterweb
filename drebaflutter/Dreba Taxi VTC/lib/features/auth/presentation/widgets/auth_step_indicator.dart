import 'package:flutter/material.dart';

import '../../../../core/constants/app_animations.dart';
import '../../../../core/theme/app_theme.dart';

/// Indicateur 3 étapes — discret, animé (même courbe que la nav. slide).
class AuthStepIndicator extends StatelessWidget {
  const AuthStepIndicator({
    super.key,
    required this.currentStep,
    this.totalSteps = 3,
  });

  /// Index 0-based.
  final int currentStep;
  final int totalSteps;

  @override
  Widget build(BuildContext context) {
    final reduceMotion =
        MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    final duration =
        reduceMotion ? Duration.zero : AppAnimations.navigationForward;

    return Semantics(
      label: 'Étape ${currentStep + 1} sur $totalSteps',
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: List.generate(totalSteps, (index) {
          final active = index <= currentStep;
          final current = index == currentStep;
          return AnimatedContainer(
            duration: duration,
            curve: Curves.easeOutCubic,
            margin: const EdgeInsets.symmetric(horizontal: 4),
            width: current ? 22 : 8,
            height: 8,
            decoration: BoxDecoration(
              color: active
                  ? AppTheme.accentGold
                  : AppTheme.accentGold.withValues(alpha: 0.22),
              borderRadius: BorderRadius.circular(99),
            ),
          );
        }),
      ),
    );
  }
}
