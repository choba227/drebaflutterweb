import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../core/theme/app_theme.dart';

/// Choix après connexion Google / email sans profil Firestore lié.
enum AccountLinkChoice { linkExisting, createNew }

/// Propose explicitement de lier un compte téléphone existant ou d'en créer un nouveau.
Future<AccountLinkChoice?> showAccountLinkChoiceSheet({
  required BuildContext context,
  required bool isClient,
  String? providerLabel,
}) {
  final provider = providerLabel ?? 'cette méthode';
  final role = isClient ? 'client' : 'chauffeur';

  return showModalBottomSheet<AccountLinkChoice>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) {
      final theme = Theme.of(ctx);
      final bottom = MediaQuery.paddingOf(ctx).bottom;
      return Container(
        margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        padding: EdgeInsets.fromLTRB(20, 12, 20, 16 + bottom),
        decoration: BoxDecoration(
          color: theme.colorScheme.surface,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: AppTheme.grey300,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Text(
              'Continuer avec $provider',
              style: GoogleFonts.poppins(
                fontSize: 18,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Avez-vous déjà un compte $role Dreba avec votre numéro de téléphone ?',
              style: GoogleFonts.poppins(
                fontSize: 14,
                height: 1.45,
                color: AppTheme.grey600,
              ),
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: () =>
                  Navigator.pop(ctx, AccountLinkChoice.linkExisting),
              icon: const Icon(Icons.link_rounded),
              label: Text(
                'Lier à mon numéro existant',
                style: GoogleFonts.poppins(fontWeight: FontWeight.w600),
              ),
              style: FilledButton.styleFrom(
                backgroundColor: AppTheme.primaryOrange,
                foregroundColor: Colors.black,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: () => Navigator.pop(ctx, AccountLinkChoice.createNew),
              icon: const Icon(Icons.person_add_outlined),
              label: Text(
                isClient ? 'Créer un nouveau compte' : 'Inscription chauffeur complète',
                style: GoogleFonts.poppins(fontWeight: FontWeight.w600),
              ),
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              isClient
                  ? 'La liaison conserve votre historique, solde et réservations.'
                  : 'L\'inscription complète (permis, véhicule) est obligatoire pour les nouveaux chauffeurs.',
              style: GoogleFonts.poppins(
                fontSize: 11,
                height: 1.35,
                color: AppTheme.grey600,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      );
    },
  );
}
