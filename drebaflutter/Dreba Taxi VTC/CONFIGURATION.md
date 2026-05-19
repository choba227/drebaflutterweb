# Guide de Configuration - Dréba VTC Flutter

## 🔥 Configuration Firebase

### 1. Android

1. Téléchargez `google-services.json` depuis la console Firebase
2. Placez-le dans `android/app/google-services.json`
3. Ajoutez dans `android/build.gradle`:
```gradle
buildscript {
    dependencies {
        classpath 'com.google.gms:google-services:4.4.0'
    }
}
```
4. Ajoutez dans `android/app/build.gradle`:
```gradle
apply plugin: 'com.google.gms.google-services'
```

### 2. iOS

1. Téléchargez `GoogleService-Info.plist` depuis la console Firebase
2. Placez-le dans `ios/Runner/GoogleService-Info.plist`
3. Ouvrez `ios/Runner.xcworkspace` dans Xcode
4. Ajoutez le fichier au projet dans Xcode

### 3. Google Maps API Key

1. Obtenez une clé API Google Maps
2. Android: Ajoutez dans `android/app/src/main/AndroidManifest.xml`:
```xml
<meta-data
    android:name="com.google.android.geo.API_KEY"
    android:value="VOTRE_CLE_API"/>
```
3. iOS: Ajoutez dans `ios/Runner/Info.plist`:
```xml
<key>GMSApiKey</key>
<string>VOTRE_CLE_API</string>
```

## 📱 Configuration des Permissions

### Android
Les permissions sont déjà configurées dans `AndroidManifest.xml`

### iOS
Les permissions sont déjà configurées dans `Info.plist`

## 🚀 Lancement de l'application

1. Installer les dépendances:
```bash
flutter pub get
```

2. Générer les fichiers Firebase:
```bash
flutterfire configure
```

3. Lancer l'application:
```bash
flutter run
```

## ⚠️ Notes importantes

- Remplacez `YOUR_GOOGLE_MAPS_API_KEY` par votre vraie clé API
- Remplacez `YOUR_ANDROID_APP_ID` et `YOUR_IOS_APP_ID` dans `firebase_options.dart`
- Assurez-vous que Firebase est correctement configuré pour Android et iOS
- Le projet utilise la même base de données Firebase que la version web
