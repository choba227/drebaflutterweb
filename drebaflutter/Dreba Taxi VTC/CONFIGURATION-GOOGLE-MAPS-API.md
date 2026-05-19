# Configuration Google Maps API

Ce guide vous explique comment activer les APIs Google Maps nécessaires pour l'application Dréba VTC.

## APIs Requises

D'après l'analyse du code, les APIs suivantes sont nécessaires :

### ✅ Obligatoires

1. **Maps SDK for Android** - Affichage des cartes sur Android
2. **Maps SDK for iOS** - Affichage des cartes sur iOS
3. **Maps JavaScript API** - Affichage des cartes sur **Web** (`flutter run -d chrome` / Edge)
4. **Geocoding API** - Conversion coordonnées ↔ adresses (utilisé dans `LocationService`)

### ❌ Non nécessaire

- **Directions API** - Non utilisé (l'application utilise OSRM pour les itinéraires)

## Étapes d'Activation

### 1. Accéder à Google Cloud Console

1. Allez sur [Google Cloud Console](https://console.cloud.google.com/)
2. Connectez-vous avec votre compte Google
3. Sélectionnez ou créez un projet

### 2. Activer les APIs

#### Option A : Via l'interface graphique

1. Dans le menu latéral, allez dans **APIs & Services** > **Library**
2. Recherchez et activez les APIs suivantes :
   - **Maps SDK for Android**
   - **Maps SDK for iOS**
   - **Maps JavaScript API** (pour le web)
   - **Geocoding API**

#### Option B : Via les liens directs

Cliquez sur les liens suivants pour activer directement chaque API :

- [Maps SDK for Android](https://console.cloud.google.com/apis/library/maps-android-backend.googleapis.com)
- [Maps SDK for iOS](https://console.cloud.google.com/apis/library/maps-ios-backend.googleapis.com)
- [Maps JavaScript API](https://console.cloud.google.com/apis/library/maps-backend.googleapis.com) *(pour flutter run -d chrome/edge)*
- [Geocoding API](https://console.cloud.google.com/apis/library/geocoding-backend.googleapis.com)

### 3. Vérifier la Clé API

1. Allez dans **APIs & Services** > **Credentials**
2. Trouvez votre clé API : `90501bf855ccc0ebe5e6c8586e21bc87f6ec8dcc45305ba0b98ab40ae48214ea`
3. Cliquez sur la clé pour l'éditer

### 4. Configurer les Restrictions de la Clé API (Recommandé)

#### Restrictions d'application

**Pour Android :**
- Cliquez sur **Application restrictions**
- Sélectionnez **Android apps**
- Cliquez sur **Add an item**
- Entrez le **Package name** : `com.dreba.taxi.vtc` (ou votre package name)
- Ajoutez le **SHA-1 certificate fingerprint** de votre clé de signature

**Pour obtenir le SHA-1 :**
```bash
# Pour debug
keytool -list -v -keystore ~/.android/debug.keystore -alias androiddebugkey -storepass android -keypass android

# Pour release (remplacez le chemin par votre keystore)
keytool -list -v -keystore /path/to/your/keystore.jks -alias your-key-alias
```

**Pour iOS :**
- Cliquez sur **Application restrictions**
- Sélectionnez **iOS apps**
- Cliquez sur **Add an item**
- Entrez le **Bundle ID** : `com.dreba.taxi.vtc` (ou votre bundle ID)

**Pour Web (local + production) — important pour `flutter run` sur navigateur :**
- Cliquez sur **Application restrictions**
- Sélectionnez **HTTP referrers (websites)**
- Cliquez sur **Add an item** et ajoutez :
  - `http://localhost:*/*` — développement local (n'importe quel port)
  - `http://127.0.0.1:*/*` — alternative localhost
  - `https://votre-domaine.com/*` — votre domaine en production
- Si vous utilisez **une seule clé** pour tout : ajoutez les referrers Web **en plus** des restrictions Android/iOS (ou créez une clé dédiée au web)

#### Restrictions d'API

1. Cliquez sur **API restrictions**
2. Sélectionnez **Restrict key**
3. Cochez uniquement les APIs suivantes :
   - ✅ Maps SDK for Android
   - ✅ Maps SDK for iOS
   - ✅ Maps JavaScript API
   - ✅ Geocoding API
4. Cliquez sur **Save**

### 5. Vérifier les Quotas

1. Allez dans **APIs & Services** > **Dashboard**
2. Vérifiez que les APIs suivantes sont listées :
   - Maps SDK for Android
   - Maps SDK for iOS
   - Geocoding API

### 6. Tester la Configuration

#### Test Android

1. Compilez et lancez l'application :
   ```bash
   cd "drebaflutter/Dreba Taxi VTC"
   flutter run
   ```

2. Vérifiez que les cartes s'affichent correctement
3. Testez la sélection de localisation sur la carte
4. Vérifiez que le géocodage fonctionne (adresses affichées)

#### Test iOS

1. Compilez et lancez l'application :
   ```bash
   cd "drebaflutter/Dreba Taxi VTC"
   flutter run
   ```

2. Vérifiez que les cartes s'affichent correctement
3. Testez la sélection de localisation sur la carte
4. Vérifiez que le géocodage fonctionne (adresses affichées)

## Dépannage

### Erreur : "RefererNotAllowedMapError" (Web uniquement)

**Cause :** En exécutant `flutter run` sur Chrome/Edge, l'app tourne sur `http://localhost:xxxx` ou `http://127.0.0.1:xxxx`. La clé API ne autorise pas ces referrers.

**Solution :**
1. Google Cloud Console → **APIs & Services** → **Credentials**
2. Modifiez la clé API utilisée dans `web/index.html`
3. Sous **Application restrictions**, sélectionnez **HTTP referrers (websites)**
4. Ajoutez :
   - `http://localhost:*/*`
   - `http://127.0.0.1:*/*`
5. Enregistrez et attendez 1–2 minutes avant de réessayer

**Alternative :** Tester sur un appareil Android au lieu du web : `flutter run -d <device_id>`

### Erreur : "This API project is not authorized to use this API"

**Solution :** L'API n'est pas activée. Suivez les étapes 2 pour activer les APIs nécessaires.

### Erreur : "This IP, site or mobile application is not authorized to use this API key"

**Solution :** Les restrictions de la clé API sont trop strictes. Vérifiez les restrictions d'application dans l'étape 4.

### La carte ne s'affiche pas

**Vérifications :**
1. La clé API est correctement configurée dans `AndroidManifest.xml` et `Info.plist`
2. Les APIs sont activées dans Google Cloud Console
3. Les restrictions de la clé API permettent votre application
4. Vous avez une connexion Internet active

### Le géocodage ne fonctionne pas

**Vérifications :**
1. L'API Geocoding est activée
2. La clé API a les permissions pour Geocoding API
3. Vérifiez les quotas dans Google Cloud Console

## Quotas et Facturation

### Quotas Gratuits (par mois)

- **Maps SDK for Android** : 28 000 chargements de carte
- **Maps SDK for iOS** : 28 000 chargements de carte
- **Geocoding API** : 40 000 requêtes

### Surveillance

1. Allez dans **APIs & Services** > **Dashboard**
2. Surveillez l'utilisation des APIs
3. Configurez des alertes de quota si nécessaire

## Support

Pour plus d'informations :
- [Documentation Google Maps Platform](https://developers.google.com/maps/documentation)
- [Guide de facturation](https://developers.google.com/maps/billing-and-pricing/pricing)
- [Support Google Cloud](https://cloud.google.com/support)
