# Dréba Taxi VTC

Application de réservation de taxis VTC (client et chauffeur) pour Android.

## Prérequis

- Flutter SDK (>= 3.0.0)
- Android SDK
- Compte Firebase (Firestore, Auth, Storage, Messaging)

## Lancer l'app

```bash
flutter pub get
flutter run
```

## Build release Android

1. **Première fois – keystore**  
   - Créer le keystore : à la racine du projet, exécuter `.\android\create_keystore.ps1` (Windows) ou voir `DEPLOY_GOOGLE_PLAY.md` pour la commande `keytool`.
   - Copier `android/key.properties.example` en `android/key.properties` et remplir `storePassword`, `keyPassword` (ceux choisis à l’étape précédente), `keyAlias=dreba`, `storeFile=../upload-keystore.jks`.
2. **Build** (sans `key.properties`, le build utilise la signature debug ; avec `key.properties`, l’AAB est signé pour le Play Store) :
   ```bash
   flutter build appbundle --release
   ```
   Fichier généré : `build/app/outputs/bundle/release/app-release.aab`.
   Pour un APK : `flutter build apk --release`.

## Variables d'environnement / Configuration

- **Google Maps** : clé API dans `android/app/src/main/AndroidManifest.xml` (meta-data `com.google.android.geo.API_KEY`). En prod, préférer une clé restreinte et `--dart-define=GOOGLE_MAPS_API_KEY=xxx` si l’app lit une config centralisée.
- **Sentry** (crashes en production) : optionnel. Créer un projet sur [sentry.io](https://sentry.io), récupérer le DSN, puis :
  ```bash
  flutter run --dart-define=SENTRY_DSN=https://xxx@sentry.io/xxx
  flutter build appbundle --release --dart-define=SENTRY_DSN=https://xxx@sentry.io/xxx
  ```
  Sans `SENTRY_DSN`, l’app tourne normalement ; les erreurs ne sont pas envoyées à Sentry.
- **Firebase** : `lib/core/config/firebase_options.dart` est généré par FlutterFire CLI (`flutterfire configure`). Les clés qu’il contient sont des identifiants côté client : en production, les restreindre dans la console Google Cloud (par domaine, nom de package, etc.). Ne jamais y mettre de clés de compte de service ni de secrets backend.
- **Google Sign-In (web)** : le Web Client ID ne doit pas être en clair dans le dépôt. Pour le **build web** :
  1. Créer `.env.local` à la racine avec : `GOOGLE_SIGNIN_CLIENT_ID=xxx.apps.googleusercontent.com`
  2. Lancer `node scripts/inject_web_client_id.js` puis `flutter build web`.
  En CI, définir la variable d'environnement `GOOGLE_SIGNIN_CLIENT_ID` avant d'exécuter le script.

## Firebase (règles de sécurité)

Vérifier que les règles Firestore et Storage sont restrictives (accès selon `auth.uid` et rôles). Consulter la doc Firebase pour adapter `firestore.rules` et `storage.rules`.

**Paiements en échec** : en cas de débit portefeuille client impossible après marquage de la course terminée, l’app enregistre une alerte dans la collection `failedPaymentAlerts` (bookingId, invoiceId, reason, detail). Le tableau de bord admin (à la racine du dépôt) propose l’onglet « Paiements en échec » pour les consulter et traiter les cas (recharge client, clôture manuelle si besoin).

## Structure

- `lib/core` : services, thème, routing, config.
- `lib/features` : auth, client, driver, reservation, settings, legal, etc.

## Tests

```bash
flutter test
```

## Application ID

- Android : `com.dreba.taxivtc` (défini dans `android/app/build.gradle.kts`).
