# Configuration Firebase pour Dréba VTC

Ce guide vous aidera à configurer Firebase correctement pour l'application Flutter.

## 📋 Prérequis

1. Un compte Firebase (https://console.firebase.google.com/)
2. Flutter CLI installé
3. Firebase CLI installé (`npm install -g firebase-tools`)

## 🔧 Configuration Firebase

### Étape 1: Installer FlutterFire CLI

```bash
dart pub global activate flutterfire_cli
```

### Étape 2: Configurer Firebase pour Flutter

Exécutez la commande suivante dans le répertoire du projet :

```bash
flutterfire configure
```

Cette commande va :
- Vous connecter à votre compte Firebase
- Vous permettre de sélectionner votre projet Firebase (`testvtc-3ba2b`)
- Générer automatiquement le fichier `firebase_options.dart` avec les bonnes configurations
- Télécharger les fichiers de configuration pour Android et iOS

### Étape 3: Vérifier la configuration

#### Pour Android

1. Le fichier `google-services.json` doit être présent dans :
   ```
   android/app/google-services.json
   ```

2. Le plugin Google Services doit être ajouté dans `android/build.gradle.kts` (déjà fait)
3. Le plugin doit être appliqué dans `android/app/build.gradle.kts` (déjà fait)

#### Pour iOS

1. Le fichier `GoogleService-Info.plist` doit être présent dans :
   ```
   ios/Runner/GoogleService-Info.plist
   ```

2. Vérifiez que le fichier est ajouté au projet Xcode :
   - Ouvrez `ios/Runner.xcworkspace` dans Xcode
   - Faites glisser `GoogleService-Info.plist` dans le projet Runner
   - Cochez "Copy items if needed"

### Étape 4: Mettre à jour firebase_options.dart

Après avoir exécuté `flutterfire configure`, le fichier `lib/core/config/firebase_options.dart` sera automatiquement mis à jour avec les bonnes valeurs pour :
- Android (appId, apiKey, etc.)
- iOS (appId, apiKey, iosBundleId, etc.)
- Web (déjà configuré)

## 🚀 Vérification

### Test de la configuration

1. **Nettoyez le projet** :
   ```bash
   flutter clean
   flutter pub get
   ```

2. **Testez sur Android** :
   ```bash
   flutter run -d android
   ```

3. **Testez sur iOS** :
   ```bash
   flutter run -d ios
   ```

### Vérification des services Firebase

L'application utilise les services Firebase suivants :

- ✅ **Firebase Authentication** : Pour l'authentification des clients et chauffeurs
- ✅ **Cloud Firestore** : Pour la base de données
- ✅ **Firebase Storage** : Pour le stockage des images (photos de véhicules, etc.)
- ✅ **Firebase Cloud Messaging** : Pour les notifications push

## 📝 Configuration manuelle (si nécessaire)

Si `flutterfire configure` ne fonctionne pas, vous pouvez configurer manuellement :

### Android

1. Allez sur [Firebase Console](https://console.firebase.google.com/)
2. Sélectionnez votre projet `testvtc-3ba2b`
3. Allez dans **Paramètres du projet** > **Vos applications**
4. Cliquez sur l'icône Android
5. Entrez le package name : `com.dreba.taxivtc`
6. Téléchargez `google-services.json`
7. Placez-le dans `android/app/google-services.json`

### iOS

1. Allez sur [Firebase Console](https://console.firebase.google.com/)
2. Sélectionnez votre projet `testvtc-3ba2b`
3. Allez dans **Paramètres du projet** > **Vos applications**
4. Cliquez sur l'icône iOS
5. Entrez le Bundle ID : `com.dreba.vtc` (ou celui configuré dans Xcode)
6. Téléchargez `GoogleService-Info.plist`
7. Placez-le dans `ios/Runner/GoogleService-Info.plist`
8. Ajoutez-le au projet Xcode

### Mise à jour de firebase_options.dart

Mettez à jour manuellement les valeurs dans `lib/core/config/firebase_options.dart` :

```dart
static const FirebaseOptions android = FirebaseOptions(
  apiKey: 'VOTRE_API_KEY_ANDROID',
  appId: '1:586452104652:android:VOTRE_APP_ID',
  messagingSenderId: '586452104652',
  projectId: 'testvtc-3ba2b',
  storageBucket: 'testvtc-3ba2b.firebasestorage.app',
);

static const FirebaseOptions ios = FirebaseOptions(
  apiKey: 'VOTRE_API_KEY_IOS',
  appId: '1:586452104652:ios:VOTRE_APP_ID',
  messagingSenderId: '586452104652',
  projectId: 'testvtc-3ba2b',
  storageBucket: 'testvtc-3ba2b.firebasestorage.app',
  iosBundleId: 'com.dreba.vtc',
);
```

Vous pouvez trouver ces valeurs dans :
- `google-services.json` (pour Android)
- `GoogleService-Info.plist` (pour iOS)

## 🔐 Règles de sécurité Firestore

Assurez-vous que les règles de sécurité Firestore sont configurées. Exemple de règles de base :

```javascript
rules_version = '2';
service cloud.firestore {
  match /databases/{database}/documents {
    // Clients
    match /clients/{clientId} {
      allow read, write: if request.auth != null && request.auth.uid == clientId;
    }
    
    // Drivers
    match /drivers/{driverId} {
      allow read: if request.auth != null;
      allow write: if request.auth != null && request.auth.uid == driverId;
    }
    
    // Bookings
    match /bookings/{bookingId} {
      allow read, write: if request.auth != null;
    }
    
    // Bus bookings
    match /busBookings/{bookingId} {
      allow read, write: if request.auth != null;
    }
  }
}
```

## ✅ Checklist de configuration

- [ ] FlutterFire CLI installé
- [ ] `flutterfire configure` exécuté avec succès
- [ ] `google-services.json` présent dans `android/app/`
- [ ] `GoogleService-Info.plist` présent dans `ios/Runner/`
- [ ] Plugin Google Services ajouté dans `android/build.gradle.kts`
- [ ] Plugin Google Services appliqué dans `android/app/build.gradle.kts`
- [ ] `firebase_options.dart` mis à jour avec les bonnes valeurs
- [ ] Application testée sur Android
- [ ] Application testée sur iOS
- [ ] Règles de sécurité Firestore configurées

## 🆘 Dépannage

### Erreur : "DefaultFirebaseOptions are not configured"

Vérifiez que `firebase_options.dart` contient les bonnes valeurs pour votre plateforme.

### Erreur : "google-services.json not found"

Assurez-vous que le fichier est dans `android/app/google-services.json` et que le plugin est appliqué.

### Erreur : "GoogleService-Info.plist not found"

Assurez-vous que le fichier est dans `ios/Runner/GoogleService-Info.plist` et qu'il est ajouté au projet Xcode.

### Erreur de connexion Firebase

Vérifiez que :
1. Votre appareil/émulateur a une connexion Internet
2. Les règles de sécurité Firestore permettent l'accès
3. Les API Firebase sont activées dans la console Firebase

## 💰 Configuration tarifaire (appSettings/pricing)

Pour personnaliser les tarifs et le mode promo, créez le document Firestore :

**Chemin :** `appSettings/pricing`

```json
{
  "baseFare": 400,
  "pricePerKm": 150,
  "pricePerKmSimple": 150,
  "pricePerKmStandard": 250,
  "pricePerKmVip": 600,
  "pricePerMinute": 10,
  "commissionPercent": 20,
  "commissionPercentSimple": 15,
  "commissionPercentStandard": 15,
  "commissionPercentVip": 20,
  "taxesPercent": 5,
  "drebaPercent": 15,
  "promoActive": false,
  "promoDiscountPercent": 0,
  "updatedAt": "<timestamp>"
}
```

- **baseFare** : Prise en charge défaut / Simple (FCFA) — barème code : 400 / 700 / 1500
- **pricePerKm** : Prix au km défaut (FCFA)
- **pricePerKmSimple** : Simple 150 FCFA/km
- **pricePerKmStandard** : Standard 250 FCFA/km
- **pricePerKmVip** : VIP 600 FCFA/km
- **pricePerMinute** : Prix à la minute - embouteillage/attente (FCFA) — non facturé actuellement
- **commissionPercent** : fallback legacy (souvent VIP 20 %)
- **commissionPercentSimple** : 15 % (Taxi Simple)
- **commissionPercentStandard** : 15 % (Taxi Standard)
- **commissionPercentVip** : 20 % (Taxi VIP = 5 % impôts/police + 15 % DREBA)
- **promoActive** : true pour activer les promos
- **promoDiscountPercent** : Réduction promo (%)

> Le barème client effectif est codé dans `PricingService` (Simple 400+150/km, Standard 700+250/km, VIP 1500+600/km, nuit +25 %, aéroport +1000). Les champs Firestore ci-dessus restent pour compatibilité / admin.

## 📚 Ressources

- [Documentation FlutterFire](https://firebase.flutter.dev/)
- [Console Firebase](https://console.firebase.google.com/)
- [FlutterFire CLI](https://firebase.flutter.dev/docs/cli/)
