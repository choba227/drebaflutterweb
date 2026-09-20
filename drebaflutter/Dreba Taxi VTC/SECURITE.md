# Guide Sécurité - Dréba VTC

## 1. Clés API Google Maps / ImgBB

### ⚠️ Constat important : cette clé Maps n'est pas (et ne peut pas être) un secret caché

La clé `AIzaSyDEtdjGN2Qe9xxVZZjZBTdWdhp_o6-jedU` est déjà visible dans plusieurs
endroits qui **doivent** rester commités :

- `android/app/google-services.json` (et `android/app/google-services.json.new`) —
  générés par Firebase, listés comme `current_key`, **nécessaires au build Android**
- L'historique Git (commits précédents), même si le fichier est modifié aujourd'hui

➡️ **Retirer la clé du code Dart ne la rend pas secrète.** La seule protection
réelle est la **restriction côté Google Cloud Console** (§ci-dessous). Faire
cela est plus urgent que n'importe quel refactor de code.

### Étape 1 — Restreindre la clé maintenant (Google Cloud Console)

[console.cloud.google.com](https://console.cloud.google.com/) → **APIs & Services → Identifiants** → cliquer sur la clé `AIzaSyDEtdjGN2Qe9xxVZZjZBTdWdhp_o6-jedU` :

1. **Restrictions d'application** — créer une clé par plateforme si possible, sinon restreindre celle-ci en ajoutant toutes les entrées :
   - Android : package `com.dreba.taxivtc` + empreinte(s) SHA-1 (debug **et** release/Play App Signing — `keytool -list -v -keystore ...` ou Play Console → Intégrité de l'application)
   - iOS : bundle ID `com.dreba.taxivtc`
   - Web (HTTP referrers) : `https://votre-projet.vercel.app/*`, `https://*.vercel.app/*`, `https://testvtc-3ba2b.web.app/*`, `http://localhost/*`, domaine custom
2. **Restrictions d'API** — n'activer que : Maps SDK for Android, Maps SDK for iOS, Maps JavaScript API, Directions API, Geocoding API, Places API, Navigation SDK for Android/iOS. Ne jamais laisser "Ne pas restreindre".
3. **Quotas / budget** — définir une alerte de facturation (Billing → Budgets) au cas où la clé serait quand même abusée.

### Étape 2 — Rotation (recommandé, non bloquant)

Une fois restreinte, la clé actuelle est déjà largement protégée. Pour repartir
sur une base propre :

1. Créer une **nouvelle** clé dans Google Cloud Console avec les mêmes restrictions.
2. La renseigner uniquement via les mécanismes ci-dessous (jamais commitée en dur).
3. Une fois le nouveau déploiement confirmé partout (Android, iOS, Web, Vercel), supprimer l'ancienne clé.

### Étape 3 — Ne plus jamais commiter la clé en dur dans le code Dart/JS

Cette règle est **appliquée systématiquement** sur ce projet (voir `.cursor/rules/securite-maximale-vtc.mdc`).
`GoogleMapsConfig.apiKey` et `ImgBBConfig.apiKey` (`lib/core/config/`) n'ont
plus de `defaultValue` codée en dur — ils valent `''` si la clé n'est pas fournie.

**Dev local** :

```bash
cp dart_define.example.json dart_define.json   # fichier ignoré par git
# éditer dart_define.json et renseigner vos clés
flutter run --dart-define-from-file=dart_define.json
```

**Build local** (APK, web, etc.) : même flag `--dart-define-from-file=dart_define.json`,
ou `--dart-define=GOOGLE_MAPS_API_KEY=votre_cle --dart-define=IMGBB_API_KEY=votre_cle`.

**Android natif** (`android/app/build.gradle.kts`) : lit déjà automatiquement les
`--dart-define` (via la propriété Gradle `dart-defines` transmise par Flutter),
sinon `GOOGLE_MAPS_API_KEY` en variable d'environnement, sinon une clé de secours
codée en dur dans ce fichier — à restreindre comme ci-dessus, ou à retirer une
fois la rotation faite.

**iOS natif** (`ios/Runner/Info.plist`, clé `GMSApiKey`) : valeur codée en dur
(fichier `.plist`, pas du Dart/JS — hors périmètre strict de la règle ci-dessus).
Lue par `AppDelegate.swift` via `GMSServices.provideAPIKey`. Comme pour Android,
sa vraie protection est la restriction Cloud Console par bundle ID, pas le fait
qu'elle soit ou non visible dans le fichier.

**Vercel (déploiement web + `/api/*`)** : `scripts/vercel_build.sh` et
`api/_maps_api_key.js` ont encore une clé de secours codée en dur, **car
`GOOGLE_MAPS_API_KEY` n'est pas actuellement définie comme variable
d'environnement Vercel** (voir `DEPLOY-VERCEL.md`) — la retirer sans configurer
d'abord cette variable casserait `/api/directions`, `/api/geocode`,
`/api/places-autocomplete` et la carte web en production. Avant de la retirer :

1. Vercel → **Settings → Environment Variables** → ajouter `GOOGLE_MAPS_API_KEY`
2. Redéployer et vérifier que `/api/directions` répond toujours
3. Retirer ensuite le fallback codé en dur dans `scripts/vercel_build.sh` et `api/_maps_api_key.js`

### Fichiers à ne pas commiter

- `dart_define.json` (déjà dans `.gitignore` — utiliser `dart_define.example.json` comme modèle)
- Fichiers `.env` avec secrets (`.env`, `.env.local`)
- Toute nouvelle clé API en dur dans un fichier `.dart` ou `.js`

## 2. Firestore Rules

Les règles dans `firestore.rules` sont configurées pour :

- Authentification requise pour la plupart des opérations
- Validation des champs sur `contactMessages` (taille message ≤ 5000 caractères)
- Inscription chauffeur sans auth (statut `pending` uniquement)
- Lecture publique des chauffeurs (pour afficher les disponibles)

Déployer après modification :

```bash
firebase deploy --only firestore:rules
```

## 3. Logs - Pas de données sensibles

- **Ne pas logger** : tokens FCM, numéros de téléphone, emails, mots de passe
- `NotificationService` : les tokens FCM ne sont plus loggés
- En release, `debugPrint` est généralement désactivé ; éviter `print()` en production

Pour le monitoring d’erreurs : préférer Sentry ou Crashlytics (messages sans données personnelles).
