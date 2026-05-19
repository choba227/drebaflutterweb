# Configuration ImgBB pour le stockage des photos

Toutes les **photos** de l'application (chauffeur, véhicule, permis, reçus NITA/AMANA, profil client, etc.) sont stockées sur [ImgBB](https://imgbb.com/).

## Obtenir une clé API

1. Créez un compte sur [imgbb.com](https://imgbb.com/)
2. Allez dans **Compte** → **API** pour obtenir votre clé API gratuite

## Configuration

### Option 1 : Variable d'environnement (recommandé pour la prod)

Lors du build :

```bash
flutter run --dart-define=IMGBB_API_KEY=VOTRE_CLE_API
# ou
flutter build apk --dart-define=IMGBB_API_KEY=VOTRE_CLE_API
```

### Option 2 : Fichier de configuration

Modifiez `lib/core/config/imgbb_config.dart` et remplacez `_defaultApiKey` par votre clé :

```dart
static const String _defaultApiKey = 'votre_cle_imgbb';
```

> **Note** : Ne commitez pas la clé en clair dans le dépôt. Utilisez plutôt l'option 1 avec des variables d'environnement CI/CD.

## Fichiers concernés

- **Images** → ImgBB : photos profil, véhicule, permis, reçus (photo) NITA/AMANA
- **PDF** → Firebase Storage : reçus de recharge au format PDF (ImgBB ne gère pas les PDF)
