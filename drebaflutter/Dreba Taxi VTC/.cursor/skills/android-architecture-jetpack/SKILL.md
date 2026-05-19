---
name: android-architecture-jetpack
description: Applique l'architecture Android recommandée par developer.android.com : couches UI/Data/Domain, UDF, Jetpack Compose, ViewModel, Hilt, repositories. Utiliser lors de la conception ou du refactoring d'une app Android, choix d'architecture, ou questions sur Jetpack et Compose.
---

# Architecture Android et Jetpack

Basé sur [Guide to app architecture](https://developer.android.com/topic/architecture) et recommandations officielles Android.

## Principes d'architecture

- **Séparation des responsabilités** : ne pas mettre toute la logique dans Activity/Fragment ; ils ne font qu'héberger l'UI.
- **Layouts adaptatifs** : gérer orientation, redimensionnement, foldables.
- **Piloter l'UI par des modèles de données** : de préférence des modèles persistants (ex. base locale).
- **Single source of truth (SSOT)** : une seule entité « propriétaire » par type de donnée ; elle expose des types immuables et des fonctions pour les modifier.
- **Flux de données unidirectionnel (UDF)** : l'état va des parents vers les enfants ; les événements (ex. clics) remontent jusqu'au SSOT.

## Couches recommandées

| Couche | Rôle | Exemples |
|--------|------|----------|
| **UI** | Afficher les données, réagir aux événements | Compose, ViewModel (state holders) |
| **Domain** (optionnel) | Logique métier réutilisable entre ViewModels | Use cases / interactors |
| **Data** | Logique métier, sources de données | Repositories, data sources (réseau, DB, fichiers) |

- Les flèches de dépendance : UI → Domain (si présent) → Data. Jamais l'inverse.
- **Ne pas stocker données ou état applicatif dans les composants** (Activity, Fragment, Service, BroadcastReceiver) : ils sont éphémères et détruits par l'OS.

## UI layer

- **Éléments UI** : construire avec Jetpack Compose ; privilégier les [canonical layouts](https://developer.android.com/develop/ui/compose/layouts/adaptive/canonical-layouts) pour les grands écrans.
- **State holders** : ViewModel — expose l'état à l'UI, gère les événements, peut s'adapter aux window size classes (NavigationBar, NavigationRail, NavigationDrawer).
- Référence : [UI layer](https://developer.android.com/jetpack/guide/ui-layer).

## Data layer

- **Repositories** : un repository par type de donnée (ex. `MoviesRepository`, `PaymentsRepository`). Exposent les données, centralisent les changements, gèrent les conflits entre sources, abstraient les sources.
- **Data sources** : une source par origine (fichier, réseau, base locale). Responsabilité unique.
- Référence : [Data layer](https://developer.android.com/jetpack/guide/data-layer).

## Domain layer (optionnel)

- **Use cases / interactors** : une responsabilité par use case (ex. `GetTimeZoneUseCase`). À utiliser pour logique complexe ou partagée entre plusieurs ViewModels.
- Référence : [Domain layer](https://developer.android.com/jetpack/guide/domain-layer).

## Gestion des dépendances

- **Injection de dépendances** : privilégier **Hilt** (construction automatique, vérification à la compilation, conteneurs pour les classes Android).
- Alternative : Service locator. Éviter l'instanciation manuelle des dépendances dans les couches métier.

## Bonnes pratiques

- Ne pas stocker de données dans les composants d'app (Activity, Service, etc.).
- Réduire la dépendance directe aux classes Android (Context, Toast, etc.) en dehors des composants ; abstraire pour la testabilité.
- Frontières claires entre modules ; pas de logique réseau éparpillée, pas de mélange cache + data binding dans la même classe.
- Exposer le minimum depuis chaque module.
- Réutiliser Jetpack et librairies recommandées plutôt que réinventer le boilerplate.
- Utiliser les canonical layouts et patterns d'app pour les grands écrans : [gallery](https://developer.android.com/large-screens/gallery).
- Préserver l'état UI lors des changements de configuration (taille, orientation, fold).
- Types réutilisables et composables pour l'UI adaptative.
- Chaque partie testable isolément ; API de récupération de données bien définie.
- Types « main-safe » : le type qui fait du travail bloquant doit le déporter sur le bon thread ; ne pas bloquer le main thread.
- Persister les données pertinentes pour le mode hors ligne.

## Stack moderne typique

- **Kotlin** + **Jetpack Compose** pour l'UI.
- **ViewModel** + **StateFlow/Flow** pour l'état UI.
- **Hilt** pour l'injection de dépendances.
- **Coroutines & Flow** pour l'asynchrone et les flux.
- **Navigation** : Composant Navigation avec destinations Compose ou Fragments.
- **Data** : Room pour le local, Retrofit (ou équivalent) pour le réseau, repositories qui combinent les deux.

## Quand appliquer ce skill

- Conception ou refactoring de l'architecture d'une app Android.
- Choix de couches (UI, Domain, Data), state holders, repositories.
- Utilisation de Jetpack (Compose, ViewModel, Navigation, Room, Hilt).
- Questions sur UDF, SSOT, ou bonnes pratiques d'architecture Android.

## Références

- [Guide to app architecture](https://developer.android.com/topic/architecture)
- [Recommendations for Android architecture](https://developer.android.com/topic/architecture/recommendations)
- [UI layer](https://developer.android.com/jetpack/guide/ui-layer)
- [Data layer](https://developer.android.com/jetpack/guide/data-layer)
- [Domain layer](https://developer.android.com/jetpack/guide/domain-layer)
- [Adaptive layouts](https://developer.android.com/develop/ui/compose/layouts/adaptive)
- [Hilt](https://developer.android.com/training/dependency-injection/hilt-android)
