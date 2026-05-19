# Comment Obtenir une Clé API Google Maps

## ⚠️ Important

Pour utiliser `google_maps_flutter` dans Flutter, vous **DEVEZ** avoir une clé API Google Maps officielle depuis Google Cloud Console. SerpApi ne peut pas remplacer cela pour l'affichage des cartes.

## Étapes pour Obtenir une Clé API Google Maps

### 1. Créer un Compte Google Cloud

1. Allez sur [Google Cloud Console](https://console.cloud.google.com/)
2. Connectez-vous avec votre compte Google
3. Si vous n'avez pas de projet, créez-en un :
   - Cliquez sur le sélecteur de projet en haut
   - Cliquez sur **Nouveau projet**
   - Donnez un nom (ex: "Dreba VTC")
   - Cliquez sur **Créer**

### 2. Activer la Facturation

⚠️ **Important** : Google Maps nécessite un compte de facturation, mais offre des crédits gratuits.

1. Allez dans **Facturation** dans le menu
2. Si vous n'avez pas de compte de facturation, créez-en un
3. Google offre $200 de crédits gratuits par mois pour Maps

### 3. Activer les APIs Nécessaires

1. Allez dans **APIs & Services** > **Library**
2. Recherchez et activez :
   - **Maps SDK for Android** → [Activer](https://console.cloud.google.com/apis/library/maps-android-backend.googleapis.com)
   - **Maps SDK for iOS** → [Activer](https://console.cloud.google.com/apis/library/maps-ios-backend.googleapis.com)
   - **Geocoding API** → [Activer](https://console.cloud.google.com/apis/library/geocoding-backend.googleapis.com)

### 4. Créer une Clé API

1. Allez dans **APIs & Services** > **Credentials**
2. Cliquez sur **+ CREATE CREDENTIALS** > **API key**
3. Une nouvelle clé API sera créée
4. **Copiez la clé API** (elle ressemblera à : `AIzaSy...`)

### 5. Configurer les Restrictions (Recommandé)

1. Cliquez sur la clé API que vous venez de créer
2. **Application restrictions** :
   - Pour Android : Ajoutez le package name de votre app
   - Pour iOS : Ajoutez le Bundle ID de votre app
   - Ou laissez "None" pour le développement
3. **API restrictions** :
   - Sélectionnez "Restrict key"
   - Cochez uniquement :
     - ✅ Maps SDK for Android
     - ✅ Maps SDK for iOS
     - ✅ Geocoding API
4. Cliquez sur **Save**

### 6. Utiliser la Clé dans Flutter

Remplacez la clé dans les fichiers suivants :

**Android** : `android/app/src/main/AndroidManifest.xml`
```xml
<meta-data
    android:name="com.google.android.geo.API_KEY"
    android:value="VOTRE_CLE_API_ICI"/>
```

**iOS** : `ios/Runner/Info.plist`
```xml
<key>GMSApiKey</key>
<string>VOTRE_CLE_API_ICI</string>
```

## Différence entre Google Maps API et SerpApi

### Google Maps API (Nécessaire pour Flutter)
- ✅ Affichage de cartes interactives
- ✅ Géocodage (coordonnées ↔ adresses)
- ✅ Intégration native dans Flutter
- ❌ Nécessite un compte de facturation (mais crédits gratuits)

### SerpApi (Optionnel, pour d'autres fonctionnalités)
- ✅ Scraping de données de recherche Google
- ✅ Informations sur les entreprises
- ✅ Avis et reviews
- ❌ Ne peut pas afficher de cartes interactives
- ❌ Ne remplace pas Google Maps API

## Utiliser SerpApi en Complément (Optionnel)

Si vous voulez utiliser SerpApi pour d'autres fonctionnalités (recherche de lieux, informations d'entreprises, etc.), vous pouvez l'intégrer séparément, mais cela ne remplacera pas la nécessité d'avoir une clé Google Maps pour les cartes.

## Coûts

### Google Maps API
- **Crédits gratuits** : $200 par mois
- **Maps SDK for Android** : Gratuit jusqu'à 28 000 chargements/mois
- **Maps SDK for iOS** : Gratuit jusqu'à 28 000 chargements/mois
- **Geocoding API** : Gratuit jusqu'à 40 000 requêtes/mois

Pour la plupart des applications, les crédits gratuits sont suffisants.

### SerpApi
- Plan gratuit : 250 recherches/mois
- Plans payants : À partir de $25/mois

## Support

- [Documentation Google Maps Platform](https://developers.google.com/maps/documentation)
- [Guide de démarrage Flutter](https://developers.google.com/maps/documentation/android-sdk/start)
- [Support Google Cloud](https://cloud.google.com/support)
