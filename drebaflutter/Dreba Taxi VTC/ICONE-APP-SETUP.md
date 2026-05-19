# Configuration de l'icône Dréba VTC

L'icône (D blanc sur fond orange) est configurée pour :

## Fichier source

Placez votre icône dans : **`assets/icons/icone_logo_dreba.png`**

Format recommandé : PNG, 512×512 px minimum (fond orange, D blanc).

## Génération des icônes

### 1. Icône APK / Launcher Android

```bash
cd "drebaflutter/Dreba Taxi VTC"
flutter pub get
dart run flutter_launcher_icons
```

Génère automatiquement les tailles pour `mipmap-*` (Android).

### 2. Icônes Web (favicon, PWA)

```bash
dart run scripts/generate_icons.dart
```

Génère :
- `web/favicon.png` — onglets navigateur
- `web/icons/Icon-192.png` — PWA, Apple touch
- `web/icons/Icon-512.png` — PWA, Open Graph
- `web/icons/Icon-maskable-*.png` — icône masquée (Android)

### 3. Production / moteurs de recherche

Pour que l'icône s'affiche correctement quand on partage le lien (Facebook, Twitter, Google) :

1. Déployez le site
2. Dans `web/index.html`, remplacez les chemins relatifs par des URLs absolues pour `og:image` et `twitter:image` :
   ```html
   <meta property="og:image" content="https://votre-domaine.com/icons/Icon-512.png"/>
   <meta name="twitter:image" content="https://votre-domaine.com/icons/Icon-512.png"/>
   ```

## Récapitulatif des usages

| Usage | Fichier |
|-------|---------|
| APK Android | `android/app/src/main/res/mipmap-*/ic_launcher.png` |
| Favicon navigateur | `web/favicon.png` |
| Onglet PWA | `web/icons/Icon-192.png`, `Icon-512.png` |
| Réseaux sociaux / SEO | `web/icons/Icon-512.png` (via og:image) |
| Recherche Google | Icône visible si le site est indexé |
