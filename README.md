# Dréba VTC — Application Flutter Web

Dépôt **dédié** à l’app mobile/web Dréba (client + chauffeur), séparé du site vitrine [`testvtc`](https://github.com).

## Structure

```
drebaflutterweb/
└── drebaflutter/
    └── Dreba Taxi VTC/    ← projet Flutter (Vercel pointe ici)
        ├── lib/
        ├── web/
        ├── vercel.json
        └── scripts/vercel_build.sh
```

## Déployer sur Vercel (recommandé)

### Via le site (sans CLI)

1. Pousser ce repo sur GitHub (`drebaflutterweb`).
2. [vercel.com/new](https://vercel.com/new) → importer **drebaflutterweb**.
3. **Root Directory** → *Edit* → `drebaflutter/Dreba Taxi VTC`
4. Laisser **Build** / **Output** tels que définis dans `vercel.json`.
5. **Deploy**.

### Firebase & Google Cloud (obligatoire après le 1er déploiement)

Voir le guide complet : **[CONFIG-DOMAINES-WEB.md](CONFIG-DOMAINES-WEB.md)** (Auth, OAuth Google, Maps).

Résumé Firebase Auth → **Authorized domains** → ajouter `votre-projet.vercel.app` (sans `https://`).

### Lien depuis le site principal

Sur `testvtc/index.html`, mettre à jour le bouton « App en ligne » :

```html
<a href="https://VOTRE-PROJET.vercel.app">Utiliser l'app en ligne</a>
```

## Guide détaillé

Voir [`drebaflutter/Dreba Taxi VTC/DEPLOY-VERCEL.md`](drebaflutter/Dreba%20Taxi%20VTC/DEPLOY-VERCEL.md).

## Développement local

```powershell
cd "drebaflutter\Dreba Taxi VTC"
flutter pub get
flutter run -d chrome
```

## Pourquoi un repo séparé ?

| Avantage | Détail |
|----------|--------|
| Déploiement simple | Un seul produit = une URL Vercel |
| Builds plus rapides | Pas le site HTML/admin du monorepo |
| Équipe claire | App Flutter ≠ site marketing |
| iOS sans Mac | Web + APK Android couvrent la majorité des utilisateurs |
