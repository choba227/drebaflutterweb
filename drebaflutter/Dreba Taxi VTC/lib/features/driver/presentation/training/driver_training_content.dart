import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';

/// Version courante de la formation chauffeur (hub Uber).
const int kDriverTrainingVersion = 2;

/// Une diapositive de leçon (une idée claire).
class DriverTrainingSlide {
  const DriverTrainingSlide({
    required this.title,
    required this.body,
    this.bullets = const [],
    this.tip,
  });

  final String title;
  final String body;
  final List<String> bullets;
  final String? tip;
}

/// Un module du hub Formation.
class DriverTrainingModule {
  const DriverTrainingModule({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.accent,
    required this.slides,
  });

  final String id;
  final String title;
  final String subtitle;
  final IconData icon;
  final Color accent;
  final List<DriverTrainingSlide> slides;
}

/// Contenu pédagogique fidèle au guide et aux labels réels de l’app.
abstract final class DriverTrainingContent {
  static const List<DriverTrainingModule> modules = [
    DriverTrainingModule(
      id: 'start',
      title: 'Bien démarrer',
      subtitle: 'Compte, approbation, passer Disponible',
      icon: Icons.rocket_launch_rounded,
      accent: AppTheme.accentGold,
      slides: [
        DriverTrainingSlide(
          title: 'Inscription ≠ prêt à rouler',
          body:
              'Après l’inscription et le SMS, ton compte est en attente. '
              'Tu travailles seulement quand le statut passe à approuvé.',
          bullets: [
            'pending = dossier reçu, pas encore validé',
            'approved = tu peux démarrer',
            'rejected = contacter Dréba',
          ],
        ),
        DriverTrainingSlide(
          title: 'Les 4 onglets',
          body: 'Ton tableau de bord est simple :',
          bullets: [
            'Accueil — revenu net, Disponible, argent retirables',
            'Courses — demandes autour de toi',
            'Activité — historique des courses',
            'Finances — solde, recharges, retraits',
          ],
        ),
        DriverTrainingSlide(
          title: 'Passer Disponible',
          body:
              'Sur Accueil, active Disponible quand ton solde opérationnel '
              'est suffisant (~2 000 FCFA). Autorise la position en arrière-plan.',
          bullets: [
            'Disponible = prêt à recevoir des courses',
            'Indisponible / Hors ligne = pas de demandes',
            'Dialog Position en arrière-plan → Autoriser',
          ],
          tip: 'Sans GPS fiable, Dréba ne peut pas te proposer des courses proches.',
        ),
      ],
    ),
    DriverTrainingModule(
      id: 'money',
      title: 'Ton argent',
      subtitle: 'Deux tiroirs : ops et retirables',
      icon: Icons.account_balance_wallet_rounded,
      accent: AppTheme.primaryYellow,
      slides: [
        DriverTrainingSlide(
          title: 'Tiroir A — Solde opérationnel',
          body:
              'C’est le crédit qui te permet d’accepter des courses. '
              'La commission Dréba (15 % Simple/Standard, 20 % VIP) est prélevée '
              'surtout ici à l’acceptation.',
          bullets: [
            'Minimum pour travailler : ~2 000 FCFA',
            'Recharge via NITA, AMANA, code Dréba ou WhatsApp',
            'Bouton Recharger dans Finances',
          ],
        ),
        DriverTrainingSlide(
          title: 'Tiroir B — Argent retirables',
          body:
              'Ce sont tes gains déjà confirmés (paiements digitaux). '
              'Tu peux demander un retrait à partir de 1 000 FCFA.',
          bullets: [
            'Carte Argent retirables (Portefeuille) sur Accueil',
            'Bouton Retirer / Retrait',
            'Modes : NITA, AMANA, WhatsApp',
          ],
          tip: 'Avoir beaucoup en B ne suffit pas si A est trop bas pour accepter.',
        ),
        DriverTrainingSlide(
          title: 'Revenu net',
          body:
              'Sur Accueil, Revenu net montre ce que tu gagnes après commission. '
              'Filtre : Total, Aujourd\'hui, Cette semaine, Ce mois.',
          bullets: [
            'Après commission : ≈ 85 % (Simple/Standard) ou ≈ 80 % (VIP)',
            'Ce n’est pas le bouton de retrait',
          ],
        ),
      ],
    ),
    DriverTrainingModule(
      id: 'accept',
      title: 'Accepter une course',
      subtitle: 'Demandes, carte, commission',
      icon: Icons.handshake_rounded,
      accent: AppTheme.accentGold,
      slides: [
        DriverTrainingSlide(
          title: 'Où voir les demandes ?',
          body: 'Quand tu es Disponible :',
          bullets: [
            'Accueil → Demandes à l\'alentour',
            'Onglet Courses → liste complète',
            'Rayon réglable 2–25 km (défaut 10) dans Prise de course',
          ],
        ),
        DriverTrainingSlide(
          title: 'Avant d’accepter',
          body: 'Lis la carte : distance, type Simple/Standard/VIP, paiement, Fiabilité client.',
          bullets: [
            'Voir le trajet sur la carte → Aperçu du trajet',
            'Accepter / Prendre la course / Accepter la course',
            'Refuser si tu ne peux pas honorer',
          ],
        ),
        DriverTrainingSlide(
          title: 'Si l’app bloque l’acceptation',
          body: 'Des fenêtres peuvent apparaître pour protéger ton solde :',
          bullets: [
            'Fonds insuffisants pour accepter → Recharger',
            'Confirmer l\'utilisation des gains → Continuer ou Recharger',
            'Crédit insuffisant → recharge le solde opérationnel',
          ],
          tip: 'La commission est prélevée à l’acceptation, pas à la fin.',
        ),
      ],
    ),
    DriverTrainingModule(
      id: 'ride',
      title: 'Pendant la course',
      subtitle: 'Ordre des boutons GPS',
      icon: Icons.navigation_rounded,
      accent: Color(0xFF2E7D32), // vert navigation (lecture)
      slides: [
        DriverTrainingSlide(
          title: 'L’ordre exact',
          body: 'Une seule action principale à la fois :',
          bullets: [
            '1. Je suis arrivé (près du client)',
            '2. Démarrer la course (client à bord)',
            '3. Arrivé à destination',
            '4. Terminer la course',
          ],
        ),
        DriverTrainingSlide(
          title: 'Distances GPS',
          body: 'L’app active les boutons selon ta position :',
          bullets: [
            'Je suis arrivé → ≤ 500 m du pickup (sinon Approchez…)',
            'Arrivé à destination → ≤ 50 m',
            'GPS → Google Maps ou Waze (Autre application)',
          ],
          tip: 'Les panneaux Infos / Actions peuvent se masquer après ~30 s — ce n’est pas un bug.',
        ),
        DriverTrainingSlide(
          title: 'Chat, SOS, annulation',
          body: 'Outils pendant la course :',
          bullets: [
            'Msg → Messagerie course (messages rapides)',
            'SOS → SOS — Urgence',
            'Annuler seulement en force majeure',
          ],
          tip: 'Plus de 5 annulations après acceptation peut suspendre le compte.',
        ),
      ],
    ),
    DriverTrainingModule(
      id: 'finance',
      title: 'Finances & retrait',
      subtitle: 'Recharger, transactions, encaisser',
      icon: Icons.receipt_long_rounded,
      accent: AppTheme.accentGold,
      slides: [
        DriverTrainingSlide(
          title: 'Finances en 2 segments',
          body: 'Onglet Finances :',
          bullets: [
            'Vue d\'ensemble — soldes + Recharger / Retirer',
            'Transactions — historique filtré',
            'Encaissements par course',
          ],
        ),
        DriverTrainingSlide(
          title: 'Recharger mon compte',
          body: 'Trois voies dans l’app :',
          bullets: [
            '1. Reçu NITA/AMANA → Envoyer',
            '2. Code Dréba → Recharger',
            '3. WhatsApp → Ouvrir WhatsApp',
          ],
        ),
        DriverTrainingSlide(
          title: 'Demander un retrait',
          body: 'Dialog Retirer mes gains :',
          bullets: [
            'Minimum 1 000 FCFA',
            'Choisis NITA, AMANA ou WhatsApp',
            'Demander le retrait → attente traitement',
          ],
        ),
      ],
    ),
    DriverTrainingModule(
      id: 'safety',
      title: 'Règles & sécurité',
      subtitle: 'Annulations, litiges, bon service',
      icon: Icons.shield_rounded,
      accent: AppTheme.errorRed,
      slides: [
        DriverTrainingSlide(
          title: 'Annulations',
          body: 'N’annule qu’en cas de force majeure (panne, urgence).',
          bullets: [
            'Préviens le client via Msg',
            'Trop d’annulations → Compte suspendu',
            'Annulation tardive peut impacter la commission',
          ],
        ),
        DriverTrainingSlide(
          title: 'Signaler un problème',
          body: 'Sheet Signaler un problème → Envoyer à l\'admin. Exemples :',
          bullets: [
            'Le client n\'a pas payé',
            'Client introuvable au pickup',
            'Sécurité / danger',
          ],
        ),
        DriverTrainingSlide(
          title: 'Politesse & confiance',
          body: 'Un bon service = plus de courses et moins de litiges.',
          bullets: [
            'Salue et confirme la destination',
            'Conduis prudemment',
            'Ne demande jamais un paiement hors Dréba',
          ],
          tip: 'Tu peux revoir cette formation à tout moment dans Prise de course.',
        ),
      ],
    ),
  ];

  static DriverTrainingModule? byId(String id) {
    for (final m in modules) {
      if (m.id == id) return m;
    }
    return null;
  }
}
