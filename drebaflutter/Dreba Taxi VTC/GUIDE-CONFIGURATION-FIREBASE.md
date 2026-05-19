# 🔥 Guide de Configuration Firebase - Dréba VTC

Ce guide vous accompagne étape par étape pour configurer Firebase dans votre application Flutter.

## 📋 État actuel de votre configuration

✅ **Web** : Configuré  
⚠️ **Android** : Nécessite `google-services.json` et `appId`  
⚠️ **iOS** : Nécessite `GoogleService-Info.plist` et `appId`

## 🚀 Méthode 1 : Configuration automatique (Recommandée)

### Étape 1 : Installer FlutterFire CLI

Ouvrez un terminal PowerShell dans le dossier du projet et exécutez :

```powershell
dart pub global activate flutterfire_cli
```

### Étape 2 : Configurer Firebase

Exécutez la commande suivante dans le dossier `drebaflutter/Dreba Taxi VTC` :

```powershell
cd "drebaflutter/Dreba Taxi VTC"
flutterfire configure
```

Cette commande va :
1. Vous demander de vous connecter à Firebase (ouvrira votre navigateur)
2. Vous permettre de sélectionner votre projet : **testvtc-3ba2b**
3. Vous demander quelles plateformes configurer (Android, iOS, Web)
4. Générer automatiquement `firebase_options.dart`
5. Télécharger `google-services.json` pour Android
6. Télécharger `GoogleService-Info.plist` pour iOS

### Étape 3 : Vérifier les fichiers générés

Après l'exécution, vérifiez que ces fichiers existent :

- ✅ `lib/core/config/firebase_options.dart` (mis à jour automatiquement)
- ✅ `android/app/google-services.json` (téléchargé automatiquement)
- ✅ `ios/Runner/GoogleService-Info.plist` (téléchargé automatiquement)

### Étape 4 : Ajouter GoogleService-Info.plist à Xcode (iOS uniquement)

Si vous développez pour iOS :

1. Ouvrez Xcode :
   ```powershell
   open ios/Runner.xcworkspace
   ```
2. Dans Xcode, faites glisser `GoogleService-Info.plist` dans le dossier `Runner`
3. Cochez "Copy items if needed"
4. Assurez-vous qu'il est ajouté au target "Runner"

## 🔧 Méthode 2 : Configuration manuelle

Si `flutterfire configure` ne fonctionne pas, suivez ces étapes :

### Pour Android

1. **Aller sur Firebase Console** :
   - Allez sur https://console.firebase.google.com/
   - Sélectionnez le projet **testvtc-3ba2b**

2. **Ajouter une application Android** :
   - Cliquez sur l'icône Android dans "Vos applications"
   - Package name : `com.dreba.taxivtc`
   - Nom de l'application : `Dréba VTC` (optionnel)
   - Cliquez sur "Enregistrer l'application"

3. **Télécharger google-services.json** :
   - Téléchargez le fichier `google-services.json`
   - Placez-le dans : `android/app/google-services.json`

4. **Mettre à jour firebase_options.dart** :
   - Ouvrez `google-services.json`
   - Trouvez la section `"client"` avec `"package_name": "com.dreba.taxivtc"`
   - Copiez les valeurs suivantes :
     - `mobilesdk_app_id` → `appId` dans `firebase_options.dart`
     - `api_key` → `apiKey` dans `firebase_options.dart`

### Pour iOS

1. **Aller sur Firebase Console** :
   - Allez sur https://console.firebase.google.com/
   - Sélectionnez le projet **testvtc-3ba2b**

2. **Ajouter une application iOS** :
   - Cliquez sur l'icône iOS dans "Vos applications"
   - Bundle ID : `com.dreba.vtc` (ou celui configuré dans Xcode)
   - Nom de l'application : `Dréba VTC` (optionnel)
   - Cliquez sur "Enregistrer l'application"

3. **Télécharger GoogleService-Info.plist** :
   - Téléchargez le fichier `GoogleService-Info.plist`
   - Placez-le dans : `ios/Runner/GoogleService-Info.plist`
   - Ajoutez-le au projet Xcode (voir étape 4 de la méthode automatique)

4. **Mettre à jour firebase_options.dart** :
   - Ouvrez `GoogleService-Info.plist`
   - Trouvez les valeurs suivantes :
     - `GOOGLE_APP_ID` → `appId` dans `firebase_options.dart`
     - `API_KEY` → `apiKey` dans `firebase_options.dart`
     - `BUNDLE_ID` → `iosBundleId` dans `firebase_options.dart`

## 📝 Exemple de mise à jour de firebase_options.dart

Après avoir récupéré les valeurs, mettez à jour le fichier :

```dart
static const FirebaseOptions android = FirebaseOptions(
  apiKey: 'AIzaSyD0FvBUixogC6vcvobigUBmd2JS5fuQECw', // Depuis google-services.json
  appId: '1:586452104652:android:abc123def456', // Depuis google-services.json
  messagingSenderId: '586452104652',
  projectId: 'testvtc-3ba2b',
  storageBucket: 'testvtc-3ba2b.firebasestorage.app',
);

static const FirebaseOptions ios = FirebaseOptions(
  apiKey: 'AIzaSyD0FvBUixogC6vcvobigUBmd2JS5fuQECw', // Depuis GoogleService-Info.plist
  appId: '1:586452104652:ios:xyz789abc123', // Depuis GoogleService-Info.plist
  messagingSenderId: '586452104652',
  projectId: 'testvtc-3ba2b',
  storageBucket: 'testvtc-3ba2b.firebasestorage.app',
  iosBundleId: 'com.dreba.vtc',
);
```

## ✅ Vérification de la configuration

### 1. Nettoyer et reconstruire

```powershell
flutter clean
flutter pub get
```

### 2. Tester sur Android

```powershell
flutter run -d android
```

### 3. Tester sur iOS (si vous avez un Mac)

```powershell
flutter run -d ios
```

### 4. Vérifier les logs

Si tout est bien configuré, vous ne devriez pas voir d'erreurs Firebase au démarrage. Les erreurs courantes sont :

- ❌ `DefaultFirebaseOptions are not configured` → Vérifiez `firebase_options.dart`
- ❌ `google-services.json not found` → Vérifiez que le fichier est dans `android/app/`
- ❌ `GoogleService-Info.plist not found` → Vérifiez que le fichier est dans `ios/Runner/` et ajouté à Xcode

## 🔍 Informations du projet Firebase

- **Project ID** : `testvtc-3ba2b`
- **Package Android** : `com.dreba.taxivtc`
- **Bundle ID iOS** : `com.dreba.vtc`
- **API Key Web** : `AIzaSyD0FvBUixogC6vcvobigUBmd2JS5fuQECw`

## 🆘 Dépannage

### Erreur : "FlutterFire CLI not found"

```powershell
dart pub global activate flutterfire_cli
# Ajoutez au PATH si nécessaire
$env:PATH += ";$env:USERPROFILE\AppData\Local\Pub\Cache\bin"
```

### Erreur : "Project not found"

Assurez-vous d'être connecté au bon compte Firebase et que le projet `testvtc-3ba2b` existe.

### Erreur : "google-services.json not found" (Android)

1. Vérifiez que le fichier est dans `android/app/google-services.json`
2. Vérifiez que le plugin est appliqué dans `android/app/build.gradle.kts` :
   ```kotlin
   plugins {
       id("com.google.gms.google-services")
   }
   ```

### Erreur : "GoogleService-Info.plist not found" (iOS)

1. Vérifiez que le fichier est dans `ios/Runner/GoogleService-Info.plist`
2. Ouvrez Xcode et vérifiez que le fichier est ajouté au projet
3. Vérifiez que le Bundle ID correspond dans Xcode et Firebase

### Erreur de connexion Firebase

1. Vérifiez votre connexion Internet
2. Vérifiez que les règles Firestore permettent l'accès
3. Vérifiez que les API Firebase sont activées dans la console

## 📚 Ressources utiles

- [Documentation FlutterFire](https://firebase.flutter.dev/)
- [Console Firebase](https://console.firebase.google.com/project/testvtc-3ba2b)
- [FlutterFire CLI](https://firebase.flutter.dev/docs/cli/)
- [Guide Firebase pour Flutter](https://firebase.google.com/docs/flutter/setup)

## ✅ Checklist finale

Avant de considérer la configuration terminée, vérifiez :

- [ ] FlutterFire CLI installé
- [ ] `flutterfire configure` exécuté avec succès
- [ ] `google-services.json` présent dans `android/app/`
- [ ] `GoogleService-Info.plist` présent dans `ios/Runner/` et ajouté à Xcode
- [ ] `firebase_options.dart` contient les bonnes valeurs pour Android et iOS
- [ ] Application testée sur Android sans erreurs Firebase
- [ ] Application testée sur iOS sans erreurs Firebase (si applicable)
- [ ] Connexion client fonctionne correctement

---

**Besoin d'aide ?** Si vous rencontrez des problèmes, vérifiez les logs Flutter avec `flutter run -v` pour plus de détails.
