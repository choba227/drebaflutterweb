---
name: android-google-play-distribution
description: Guide l'agent sur la distribution et la monétisation Android via Google Play : Play Console, App Bundle, Play Billing, Play Integrity, politiques. Utiliser lors de la publication d'une app sur Google Play, configuration de la monétisation, ou questions sur Play Console et distribution Android.
---

# Distribution et Google Play (developer.android.com)

Basé sur [Distribute](https://developer.android.com/distribute) et la documentation Google Play.

## Vue d'ensemble

- **Google Play** : publication vers plus de 2,5 milliards d'appareils Android (phones, tablettes, montres, voitures, TV).
- **Play Console** : [play.google.com/console](https://play.google.com/console) — tableau de bord pour publier et gérer les apps/jeux.
- **Monétisation** : abonnements et achats in-app dans de nombreux pays, avec de multiples moyens de paiement.
- **Sécurité** : Play Integrity API, protection automatique, détection des menaces.
- **Qualité** : apps et jeux de qualité, conformes aux politiques Play.

## Build, release et mises à jour

| Sujet | Ressource officielle |
|-------|----------------------|
| **Target API / Play requirements** | [Play requirements (target-sdk)](https://developer.android.com/google/play/requirements/target-sdk) |
| **Play Feature Delivery** | Livraison de fonctionnalités à la demande |
| **Play Asset Delivery** | Livraison d'assets pour les jeux |
| **In-app updates** | Inviter l'utilisateur à mettre à jour l'app |
| **App distribution** | [App updates](https://developer.android.com/google/play/app-updates) |
| **Play Points** | Récompenses et rétention |
| **Android App Bundles** | [App Bundle](https://developer.android.com/guide/app-bundle) — format de publication recommandé (AAB) |

## Acquérir et fidéliser les utilisateurs

- **Play Engage SDK** : ré-engagement sur les surfaces on-device.
- **In-app reviews** : demander une notation/avis dans l'app.
- **Install Referrer** : récupérer les infos d'installation/référent.
- **Play Asset Delivery** : assets pour jeux.
- **Play Games Services** : fonctionnalités gaming (scores, achievements, etc.).
- **Play Games on PC** : jeu cross-platform sur PC.

## Monétisation

- **Play Billing** : [Play Billing](https://developer.android.com/distribute/play-billing) — ventes in-app (produits, abonnements).
- **Play Billing Lab** : app de test pour l'intégration Billing.
- **Codelabs** : maximiser l'intégration Billing, analyse des abandons d'achat, tarification régionale, pre-order.

## Confidentialité, sécurité et conformité

- **Play Policies** : [Play Policies](https://developer.android.com/distribute/play-policies) — expérience sûre et de confiance.
- **Play Integrity & signing** : [Integrity and signing](https://developer.android.com/google/play/integrity).
- **Play Integrity API** : [Overview](https://developer.android.com/google/play/integrity/overview) — détecter les menaces, protéger l'app.
- **Automatic protection** : protection contre les accès non autorisés.
- **Play App Signing** : gestion sécurisée des clés de signature.
- **Play Age Signals API** : signaux liés à l'âge des utilisateurs.

## Outils et ressources

- **Android App Bundles** : [guide/app-bundle](https://developer.android.com/guide/app-bundle) — construire et publier des AAB.
- **Brand & marketing** : [Marketing tools](https://developer.android.com/distribute/marketing-tools) — assets promotionnels.
- **Play Developer APIs** : [Android Publisher API](https://developers.google.com/android-publisher) — publier et gérer via API.
- **Play Services** : [Play Services](https://developer.android.com/distribute/play-services) — SDKs Google pour Android.

## Bonnes pratiques

- **Format de publication** : privilégier l'Android App Bundle (AAB) pour la taille et les fonctionnalités (feature delivery, asset delivery).
- **Target SDK** : respecter les exigences Play (niveau d'API cible et niveau minimal).
- **Politiques** : respecter les [Play Policies](https://developer.android.com/distribute/play-policies) pour éviter les rejets ou suspensions.
- **Intégrité** : utiliser Play Integrity API pour les opérations sensibles (paiements, contenu premium).
- **Signature** : utiliser Play App Signing pour la gestion des clés en production.
- **Qualité** : viser les critères [Quality](https://developer.android.com/quality) (stabilité, performance, UX, confidentialité, sécurité).

## Quand appliquer ce skill

- Publication ou mise à jour d'une app sur Google Play.
- Configuration de Play Console, App Bundle, ou feature/asset delivery.
- Intégration de Play Billing (achats, abonnements).
- Mise en place de Play Integrity, signature, ou politiques.
- Questions sur la distribution, la monétisation ou la conformité Play.

## Références

- [Distribute (Google Play)](https://developer.android.com/distribute)
- [Play Console](https://play.google.com/console)
- [App Bundle](https://developer.android.com/guide/app-bundle)
- [Play Billing](https://developer.android.com/distribute/play-billing)
- [Play Integrity](https://developer.android.com/google/play/integrity/overview)
- [Play Policies](https://developer.android.com/distribute/play-policies)
- [Quality](https://developer.android.com/quality)
