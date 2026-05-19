# 🚀 Démarrage Rapide - Configuration Firebase

## ⚡ Configuration en 3 étapes

### 1️⃣ Installer FlutterFire CLI

Ouvrez PowerShell dans ce dossier et exécutez :

```powershell
dart pub global activate flutterfire_cli
```

### 2️⃣ Configurer Firebase automatiquement

Toujours dans PowerShell, exécutez :

```powershell
flutterfire configure
```

**Suivez les instructions :**
- Connectez-vous à Firebase (s'ouvrira dans votre navigateur)
- Sélectionnez le projet : **testvtc-3ba2b**
- Sélectionnez les plateformes : **Android** et **iOS** (si applicable)
- Le script va tout configurer automatiquement !

### 3️⃣ Vérifier que ça fonctionne

```powershell
flutter clean
flutter pub get
flutter run -d android
```

## ✅ C'est tout !

Si tout s'est bien passé, vous devriez voir :
- ✅ `android/app/google-services.json` créé
- ✅ `ios/Runner/GoogleService-Info.plist` créé (si iOS)
- ✅ `lib/core/config/firebase_options.dart` mis à jour

## 🆘 Besoin d'aide ?

- **Guide complet** : Voir `GUIDE-CONFIGURATION-FIREBASE.md`
- **Script automatique** : Exécutez `.\setup_firebase_windows.ps1`
- **Configuration manuelle** : Voir la section "Méthode 2" dans le guide complet

## 📋 Informations du projet

- **Project ID Firebase** : `testvtc-3ba2b`
- **Package Android** : `com.example.dreba_taxi_vtc`
- **Bundle ID iOS** : `com.dreba.vtc`

---

**Note** : Si `flutterfire configure` ne fonctionne pas, consultez le guide complet pour la configuration manuelle.
