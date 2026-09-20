# Scaffold iOS — reconstruit manuellement (2026-09-20)

## Pourquoi ce fichier existe

Le dossier `ios/` avait été supprimé (ou jamais généré) : pas de `Runner.xcodeproj`,
pas de `AppDelegate.swift`, pas de `Podfile`. `.metadata` ne listait même pas
`ios` dans `migration.platforms`. Résultat : **le projet n'a jamais buildé sur
iOS depuis ce repo.**

Cette reconstruction a été faite **à la main, sur Windows, sans Xcode/macOS ni
Flutter fonctionnel** (SDK Flutter local corrompu / `flutter create` restait
bloqué). Chaque fichier a été écrit pour respecter la structure standard
générée par `flutter create`, mais **rien n'a pu être réellement compilé ni
ouvert dans Xcode**. Traitez ce scaffold comme une base solide à vérifier,
pas comme un projet garanti fonctionnel au premier `flutter run`.

## ✅ Ce qui est fait

- `Runner.xcodeproj/project.pbxproj` (+ workspace + scheme) : cible unique
  `Runner`, bundle ID `com.dreba.taxivtc`, iOS deployment target **16.0**
  (requis par `google_navigation_flutter`), phases Sources/Frameworks/
  Resources/Run Script/Thin Binary standard.
- `AppDelegate.swift` : `GMSServices.provideAPIKey(...)` explicite (lu depuis
  `Info.plist`) + `GeneratedPluginRegistrant`.
- `Info.plist` : permissions localisation (WhenInUse + Always), caméra, photos,
  Face ID, contacts, `GMSApiKey`, `LSApplicationQueriesSchemes` (comgooglemaps),
  `NSMotionUsageDescription` + `UIBackgroundModes: [location]` pour
  `google_navigation_flutter`, deep links `dreba://`.
- `Podfile` : template Flutter standard, `platform :ios, '16.0'`.
- `Flutter/Debug.xcconfig`, `Flutter/Release.xcconfig`, `AppFrameworkInfo.plist`,
  `Runner-Bridging-Header.h`, `Base.lproj/LaunchScreen.storyboard`, `.gitignore`.

## ⚠️ Ce qui N'EST PAS vérifié / probablement à corriger

### 1. Swift Package Manager pour `google_navigation_flutter`

`google_navigation_flutter` ne fournit **pas** de podspec CocoaPods pour iOS —
uniquement un package Swift (SPM). Les projets `flutter create` récents
génèrent automatiquement l'intégration SPM de Flutter (package local
`FlutterGeneratedPluginSwiftPackage`, références `XCLocalSwiftPackageReference`
dans `project.pbxproj`, générées/maintenues par l'outil `flutter`). **Cette
intégration n'a pas été reconstituée à la main ici** (trop spécifique/fragile
pour être fiable sans pouvoir tester). Conséquence probable : le premier
`flutter run`/`flutter build ios` peut échouer à lier `google_navigation_flutter`
tant que cette étape n'est pas faite.

**Sur un Mac, dans cet ordre :**

```bash
flutter --version   # confirmer un SDK Flutter sain (stable, >= version de pubspec.yaml)
flutter pub get
flutter build ios --config-only   # laisse l'outil Flutter (re)générer ce qui manque
```

Si ça échoue sur du Swift Package Manager manquant, la solution la plus fiable
est de laisser **l'outil Flutter lui-même** régénérer/compléter le scaffold :

```bash
flutter create --platforms=ios .
```

(sans risque pour `lib/`, `android/`, etc. — ne touche que `ios/`). Comparez
ensuite le `project.pbxproj` généré avec celui-ci et gardez la version qui
build. Si besoin, ouvrir `ios/Runner.xcworkspace` dans Xcode et ajouter le
package `google_navigation_flutter` manuellement (File → Add Package
Dependencies) est le filet de sécurité final.

### 2. Firebase — `GoogleService-Info.plist` manquant

`lib/core/config/firebase_initializer.dart` essaie d'abord `Firebase.initializeApp()`
**sans options** sur mobile (lecture native `google-services.json` / plist), et
seulement si ça échoue retombe sur `lib/core/config/firebase_options.dart` — dont
la section `ios` est **vide par défaut** (pas de fausses valeurs inventées). Sans
action, l'app afficherait une erreur Firebase claire au démarrage sur iOS
(`invalid-options`), pas un crash silencieux.

**À faire (nécessite l'accès à la console Firebase du projet `testvtc-3ba2b`) :**

1. Firebase Console → Project Settings → **Add app → iOS** → bundle ID
   `com.dreba.taxivtc` → télécharger `GoogleService-Info.plist`.
2. Placer le fichier dans `ios/Runner/GoogleService-Info.plist` (ignoré par
   git — voir `.gitignore` racine, ligne `**/GoogleService-Info.plist`).
3. Dans Xcode (`Runner.xcworkspace`) : clic droit sur le groupe `Runner` →
   **Add Files to "Runner"...** → sélectionner le plist → cocher la target
   `Runner`. (Sans cette étape Xcode, le fichier n'est pas copié dans le bundle
   même s'il existe sur disque.)
4. Alternative plus rapide si la CLI FlutterFire est installée :
   `flutterfire configure` depuis la racine du projet Flutter — régénère aussi
   `firebase_options.dart` et patche `project.pbxproj` automatiquement.

### 3. Clé Google Maps (`Info.plist` → `GMSApiKey`)

Valeur codée en dur, **volontairement** (fichier `.plist`, pas Dart/JS — voir
`SECURITE.md` à la racine du projet Flutter pour le détail complet). Cette clé
n'est de toute façon pas secrète : elle est déjà visible dans
`android/app/google-services.json`. La vraie protection est la **restriction
par bundle ID dans Google Cloud Console** — voir `SECURITE.md` § Étape 1.

### 4. Signature / Team Xcode

Aucun `DEVELOPMENT_TEAM` n'est configuré (impossible à deviner sans compte
Apple Developer). À faire dans Xcode : sélectionner la target `Runner` →
**Signing & Capabilities** → choisir votre Team, ou passer par
`flutter build ipa --export-options-plist=...` avec un profil déjà configuré.

## Premier lancement recommandé (sur Mac)

```bash
cd "drebaflutter/Dreba Taxi VTC"
flutter pub get
flutter build ios --config-only        # révèle vite les problèmes SPM/Pods
cd ios && pod install --repo-update     # pour google_maps_flutter (CocoaPods)
open Runner.xcworkspace                 # PAS Runner.xcodeproj
```

Puis dans Xcode : régler le Team de signature, ajouter le package SPM manquant
si demandé, ajouter `GoogleService-Info.plist` (§2), puis Run.

## Une fois que ça build

- Confirmer avec l'utilisateur/l'équipe que ce README peut être supprimé (ou
  archivé) une fois le projet iOS stabilisé et testé au moins une fois sur un
  vrai Mac — il documente une reconstruction, pas l'état cible permanent.
