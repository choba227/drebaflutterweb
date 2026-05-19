# Guide Sécurité - Dréba VTC

## 1. Clés API - Ne pas stocker en clair

### En production

Utilisez `--dart-define` pour passer les clés à la compilation :

```bash
flutter build apk --dart-define=GOOGLE_MAPS_API_KEY=votre_cle \
  --dart-define=IMGBB_API_KEY=votre_cle_imgbb
```

Les configs (`GoogleMapsConfig`, `ImgBBConfig`) lisent ces variables. Si non définies, les valeurs par défaut du code sont utilisées (développement uniquement).

### Web (index.html)

La clé Google Maps est aussi présente dans `web/index.html` pour l’API JS. Pour la production web, remplacer la clé ou utiliser une substitution à la compilation (CI/CD, script de build).

### Autres emplacements de la clé Google Maps

- **Android** : `android/app/src/main/AndroidManifest.xml`
- **iOS** : `ios/Runner/Info.plist`
- **Web** : `web/index.html`

Pour la prod, remplacer ou substituer via CI/CD.

### Fichiers à ne pas commiter

- Clés en dur dans les configs pour la prod
- Fichiers `.env` avec secrets (s'ils sont ajoutés plus tard)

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
