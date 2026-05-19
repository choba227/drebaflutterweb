import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../utils/haptic_feedback_helper.dart';

/// État vide illustré avec icône, titre et micro-copy.
/// Remplace les états vides basiques pour une UX plus soignée.
class EmptyStateWidget extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;
  final Color? iconColor;
  final IconData? buttonIcon;

  const EmptyStateWidget({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    this.actionLabel,
    this.onAction,
    this.iconColor,
    this.buttonIcon,
  });

  /// Aucune course
  factory EmptyStateWidget.noBookings({VoidCallback? onAction}) {
    return EmptyStateWidget(
      icon: Icons.directions_car_outlined,
      title: 'Aucune course',
      subtitle: 'Vos réservations apparaîtront ici. Réservez votre première course !',
      actionLabel: 'Réserver une course',
      onAction: onAction,
    );
  }

  /// Aucun objet perdu
  factory EmptyStateWidget.noLostItems({VoidCallback? onAction}) {
    return EmptyStateWidget(
      icon: Icons.inventory_2_outlined,
      title: 'Aucun objet perdu signalé',
      subtitle: 'Signalez un objet oublié dans un taxi Dréba.',
      actionLabel: 'Signaler un objet perdu',
      onAction: onAction,
    );
  }

  /// Aucun favori
  factory EmptyStateWidget.noFavorites({VoidCallback? onAction}) {
    return EmptyStateWidget(
      icon: Icons.favorite_outline,
      title: 'Aucun lieu favori',
      subtitle: 'Ajoutez vos adresses préférées pour réserver plus rapidement.',
      actionLabel: 'Ajouter un favori',
      onAction: onAction,
    );
  }

  /// Aucune demande (chauffeur)
  factory EmptyStateWidget.noRequests() {
    return const EmptyStateWidget(
      icon: Icons.search,
      title: 'Aucune demande proche',
      subtitle: 'Les demandes dans votre rayon apparaîtront ici. Restez en ligne !',
    );
  }

  /// Erreur réseau
  factory EmptyStateWidget.networkError({VoidCallback? onRetry}) {
    return EmptyStateWidget(
      icon: Icons.wifi_off_rounded,
      title: 'Connexion perdue',
      subtitle: 'Vérifiez votre connexion internet et réessayez.',
      actionLabel: 'Réessayer',
      onAction: onRetry,
      iconColor: AppTheme.errorRed,
      buttonIcon: Icons.refresh_rounded,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = iconColor ?? AppTheme.grey400;

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 64,
              color: color,
            ),
            const SizedBox(height: 20),
            Text(
              title,
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
                color: theme.colorScheme.onSurface,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              subtitle,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: AppTheme.grey600,
              ),
              textAlign: TextAlign.center,
            ),
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: 24),
              ElevatedButton.icon(
                onPressed: () {
                  HapticFeedbackHelper.medium();
                  onAction?.call();
                },
                icon: Icon(buttonIcon ?? Icons.add_rounded, size: 20, color: theme.colorScheme.onPrimary),
                label: Text(actionLabel!),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.accentGold,
                  foregroundColor: AppTheme.primaryBlack,
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
