# Vérification Rapide - Google Maps API

## Checklist de Vérification

### ✅ 1. Clé API Configurée

- [x] **Android** : Clé API ajoutée dans `android/app/src/main/AndroidManifest.xml`
- [x] **iOS** : Clé API ajoutée dans `ios/Runner/Info.plist`

**Clé API utilisée :** `90501bf855ccc0ebe5e6c8586e21bc87f6ec8dcc45305ba0b98ab40ae48214ea`

### ⚠️ 2. APIs à Activer dans Google Cloud Console

Connectez-vous à [Google Cloud Console](https://console.cloud.google.com/) et vérifiez que ces APIs sont **ACTIVÉES** :

#### APIs Obligatoires :

1. **Maps SDK for Android**
   - Lien direct : https://console.cloud.google.com/apis/library/maps-android-backend.googleapis.com
   - Statut : ⬜ À vérifier

2. **Maps SDK for iOS**
   - Lien direct : https://console.cloud.google.com/apis/library/maps-ios-backend.googleapis.com
   - Statut : ⬜ À vérifier

3. **Geocoding API**
   - Lien direct : https://console.cloud.google.com/apis/library/geocoding-backend.googleapis.com
   - Statut : ⬜ À vérifier

### 📋 3. Comment Vérifier l'Activation

1. Allez sur [Google Cloud Console](https://console.cloud.google.com/)
2. Sélectionnez votre projet
3. Allez dans **APIs & Services** > **Library**
4. Recherchez chaque API dans la liste
5. Si l'API affiche "ENABLE" (Activer), cliquez dessus puis sur "ENABLE"
6. Si l'API affiche "MANAGE" (Gérer), elle est déjà activée ✅

### 🔐 4. Restrictions de la Clé API (Recommandé)

1. Allez dans **APIs & Services** > **Credentials**
2. Cliquez sur votre clé API
3. Vérifiez les restrictions :

   **Application restrictions :**
   - Android : Package name + SHA-1 (pour production)
   - iOS : Bundle ID (pour production)
   - Ou "None" pour le développement

   **API restrictions :**
   - ✅ Maps SDK for Android
   - ✅ Maps SDK for iOS
   - ✅ Geocoding API

### 🧪 5. Test Rapide

Une fois les APIs activées, testez l'application :

```bash
# Android
flutter run

# iOS (nécessite Mac + Xcode)
flutter run
```

**Vérifications :**
- [ ] La carte s'affiche correctement
- [ ] Les marqueurs apparaissent
- [ ] Le géocodage fonctionne (adresses affichées)
- [ ] Pas d'erreurs dans la console

### ❌ Erreurs Courantes

#### "This API project is not authorized to use this API"
→ **Solution :** Activez l'API dans Google Cloud Console

#### "This IP, site or mobile application is not authorized"
→ **Solution :** Vérifiez les restrictions de la clé API

#### Carte grise ou vide
→ **Solution :** Vérifiez que la clé API est correcte et que les APIs sont activées

### 📚 Documentation Complète

Consultez `CONFIGURATION-GOOGLE-MAPS-API.md` pour un guide détaillé.
