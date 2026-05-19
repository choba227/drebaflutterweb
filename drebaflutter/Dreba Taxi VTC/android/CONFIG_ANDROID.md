# Configuration Android – Carte et authentification

## 1. Carte Google Maps qui ne s’affiche pas

- **Clé API** : La clé est injectée via `build.gradle.kts` (dart-defines, propriété ou variable d’environnement `GOOGLE_MAPS_API_KEY`) et le `AndroidManifest.xml` (meta-data `com.google.android.geo.API_KEY`).
- **Google Cloud Console** : Pour le projet lié à cette clé, activer :
  - **Maps SDK for Android**
  - **Directions API** (si vous utilisez les itinéraires)
- Vérifier que la clé n’est pas restreinte à un package name différent de `com.dreba.taxivtc` (ou ajouter ce package dans les restrictions).

## 2. Connexion Google / SMS : "app identifier" ou "Play Integrity" / "reCAPTCHA"

Ces erreurs viennent en général de la configuration Firebase / Play Integrity pour l’app Android.

- **Firebase Console** → projet → Paramètres du projet → **Vos applications**.
- Sélectionner l’application Android (package `com.dreba.taxivtc`).
- **Empreinte de certificat SHA-1** : ajouter le SHA-1 de votre keystore (debug et release).
  - Debug : `keytool -list -v -keystore ~/.android/debug.keystore -alias androiddebugkey -storepass android`
  - Release : utiliser le keystore avec lequel vous signez l’APK.
- Télécharger à nouveau **google-services.json** et le placer dans `android/app/`.
- Rebuild l’app.

Sans SHA-1 correct, la vérification téléphone (SMS) et parfois Google Sign-In peuvent échouer avec des messages liés à l’"app identifier" ou à reCAPTCHA.
