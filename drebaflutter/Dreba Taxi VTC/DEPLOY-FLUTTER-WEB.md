# Déployer Dréba VTC en Flutter Web (sans Mac / iOS)

> **Vercel** : voir [DEPLOY-VERCEL.md](./DEPLOY-VERCEL.md) pour déployer sur `*.vercel.app` (recommandé si vous utilisez déjà Vercel).

L’app Flutter peut aussi être déployée sur **Firebase Hosting** à l’URL :

**https://testvtc-3ba2b.web.app/app/**

Le site vitrine (`index.html`, admin, etc.) reste à la racine ; l’app complète (client + chauffeur) est sous `/app/`.

## Avantages

- Accessible depuis **iPhone, iPad, PC** sans App Store
- **PWA** : « Ajouter à l’écran d’accueil » sur mobile
- Même backend Firebase que l’APK Android
- Mises à jour instantanées après `firebase deploy`

## Prérequis

1. [Flutter SDK](https://docs.flutter.dev/get-started/install) avec `flutter doctor` OK pour **Chrome/Web**
2. [Firebase CLI](https://firebase.google.com/docs/cli) : `npm install -g firebase-tools` puis `firebase login`
3. Projet Firebase : `testvtc-3ba2b`

## Build (Windows)

```powershell
cd "drebaflutter\Dreba Taxi VTC"
.\scripts\build_web_release.ps1
```

Le script :

1. Lance `flutter build web --release --base-href /app/`
2. Copie `build/web/` vers `app/` à la racine du dépôt

## Déploiement

```powershell
cd C:\Users\T460s\Documents\GitHub\testvtc
firebase deploy --only hosting
```

## Google Sign-In (web)

1. Console Google Cloud → identifiants OAuth **Web**
2. Origines JavaScript autorisées :
   - `https://testvtc-3ba2b.web.app`
   - `http://localhost` (tests locaux)
3. Créer `drebaflutter/Dreba Taxi VTC/.env.local` :

```env
GOOGLE_SIGNIN_CLIENT_ID=VOTRE_CLIENT_ID.apps.googleusercontent.com
```

4. Relancer le script de build (injection dans `web/index.html`)

## Firebase Console (une fois)

1. **Authentication** → méthodes : Email/téléphone, Google (domaine autorisé)
2. **Hosting** → domaine `testvtc-3ba2b.web.app`
3. **Maps** : clé API avec restriction HTTP referrer pour votre domaine (déjà dans `web/index.html`)

## Test local

```powershell
cd "drebaflutter\Dreba Taxi VTC"
flutter run -d chrome
```

Ou après build :

```powershell
cd app
npx --yes serve -l 5050
# Ouvrir http://localhost:5050/app/ si base-href /app/
```

## Limites web vs Android

| Fonction | Android | Web |
|----------|---------|-----|
| Connexion PIN / Firebase | Oui | Oui |
| Carte Google Maps | Oui | Oui |
| Géolocalisation | Oui | Oui (permission navigateur) |
| Notifications push FCM | Oui | Limité (navigateur) |
| Biométrie | Oui | Non |
| Scan QR NITA/AMANA | Caméra | Saisie manuelle / upload |
| Arrière-plan GPS chauffeur | Oui | Non (onglet actif) |

## Dépannage

- **Écran blanc** : vérifier la console navigateur ; config Firebase web dans `firebase_options.dart`
- **404 sur /app/** : relancer `build_web_release.ps1` puis `firebase deploy`
- **Google Maps grise** : activer Maps JavaScript API + facturation sur le projet Google Cloud
