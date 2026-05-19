import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/haptic_feedback_helper.dart';
import '../../../../core/utils/responsive_helper.dart';

/// Page Politique de confidentialité (RGPD).
class PrivacyPolicyPage extends StatelessWidget {
  const PrivacyPolicyPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          'Politique de confidentialité',
          style: GoogleFonts.poppins(fontWeight: FontWeight.w700),
        ),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () {
            HapticFeedbackHelper.light();
            context.pop();
          },
        ),
      ),
      body: SingleChildScrollView(
        padding: EdgeInsets.all(ResponsiveHelper.horizontalPadding(context)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _paragraph(
              'Dréba Taxi VTC collecte et traite les données personnelles nécessaires au fonctionnement du service de réservation de courses (compte, position, trajets, paiements).',
            ),
            _paragraph(
              'Données collectées : identité (nom, téléphone, email), position GPS pendant la course, historique des trajets et des transactions. Les données sont stockées sur des serveurs sécurisés (Firebase / Google Cloud).',
            ),
            _paragraph(
              'Vos données ne sont pas vendues à des tiers. Elles sont utilisées pour la réservation, le paiement, le support et le respect des obligations légales.',
            ),
            _paragraph(
              'Vous disposez d\'un droit d\'accès, de rectification, de suppression et à la portabilité de vos données. Pour toute demande : contactez-nous via l\'onglet Contact / Support de l\'application.',
            ),
            _paragraph(
              'Connexion avec Google : si vous utilisez « Se connecter avec Google », nous recevons votre identifiant et les informations de profil de base nécessaires au compte (conformément à la politique de confidentialité de Google).',
            ),
            _paragraph(
              'Dernière mise à jour : 2026. Nous pouvons mettre à jour cette politique ; les changements seront publiés dans l\'application.',
            ),
          ],
        ),
      ),
    );
  }

  Widget _paragraph(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Text(
        text,
        style: GoogleFonts.poppins(fontSize: 15, color: AppTheme.grey700),
      ),
    );
  }
}
