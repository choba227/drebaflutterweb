# Déployer Dréba VTC (Flutter Web) sur Vercel

Repo dédié : **`drebaflutterweb`** (app Flutter uniquement).  
Le site vitrine reste dans le repo **`testvtc`**.

| Repo | Contenu | Vercel Root Directory |
|------|---------|------------------------|
| `drebaflutterweb` | App Flutter | `drebaflutter/Dreba Taxi VTC` |
| `testvtc` | Site HTML + admin | racine (autre projet Vercel) |

## 1. Créer le projet Vercel

1. [vercel.com](https://vercel.com) → **Add New Project**
2. Importer le repo GitHub **`drebaflutterweb`**
3. **Root Directory** : cliquer *Edit* → choisir  
   `drebaflutter/Dreba Taxi VTC`
4. Framework Preset : **Other** (détecté via `vercel.json`)
5. Build Command : `bash scripts/vercel_build.sh` (déjà dans `vercel.json`)
6. Output Directory : `build/web`
7. Deploy

URL typique : `https://votre-projet.vercel.app`

## 2. Firebase — domaines autorisés

Guide détaillé avec captures logiques : **`CONFIG-DOMAINES-WEB.md`** (racine du repo).

Console Firebase → **Authentication** → **Settings** → **Authorized domains** :

- `votre-projet.vercel.app` (sans `https://`, un domaine par ligne)
- `votre-domaine.com` (si domaine personnalisé)
- `localhost` (déjà présent pour les tests)

**Pas de wildcard** (`*.vercel.app` n’est pas accepté par Firebase Auth).

## 3. Google Sign-In (optionnel)

1. [Google Cloud Console](https://console.cloud.google.com/) → identifiants OAuth **Web**
2. **Origines JavaScript autorisées** :
   - `https://votre-projet.vercel.app`
   - `http://localhost`
3. Vercel → **Settings** → **Environment Variables** :

| Variable | Exemple |
|----------|---------|
| `GOOGLE_SIGNIN_CLIENT_ID` | `xxx.apps.googleusercontent.com` |

4. Redéployer (Redeploy)

## 4. Variables Firebase (optionnel)

Les valeurs par défaut dans `lib/core/config/firebase_options.dart` suffisent pour `testvtc-3ba2b`. Pour les surcharger sur Vercel :

| Variable |
|----------|
| `FIREBASE_WEB_API_KEY` |
| `FIREBASE_WEB_APP_ID` |
| `FIREBASE_WEB_AUTH_DOMAIN` |
| `FIREBASE_WEB_PROJECT_ID` |
| `FIREBASE_WEB_STORAGE_BUCKET` |
| `FIREBASE_WEB_MESSAGING_SENDER_ID` |
| `FIREBASE_WEB_MEASUREMENT_ID` |

## 5. Google Maps

Dans Google Cloud → **APIs & Services** → clé Maps (celle dans `web/index.html`) :

- Restrictions **HTTP referrers** :
  - `https://votre-projet.vercel.app/*`
  - `https://*.vercel.app/*` (preview deployments)

## 6. Déploiement en CLI

```bash
cd "drebaflutter/Dreba Taxi VTC"
npm i -g vercel
vercel login
vercel --prod
```

## 7. Domaine personnalisé

Vercel → **Settings** → **Domains** → ajouter `app.dreba.ne` (exemple), puis le même domaine dans Firebase Authorized domains et Maps referrers.

## 8. Lien depuis le site principal

Sur `index.html` (racine), pointez le bouton « App en ligne » vers votre URL Vercel :

```html
<a href="https://VOTRE-PROJET.vercel.app">Utiliser l'app en ligne</a>
```

## Dépannage

| Problème | Solution |
|----------|----------|
| Build échoue « flutter not found » | Vérifier que `scripts/vercel_build.sh` est exécutable ; Vercel utilise Linux |
| `auth/unauthorized-domain` | Ajouter le domaine `.vercel.app` dans Firebase Auth |
| Carte grise | Activer Maps JavaScript API + referrer Vercel sur la clé |
| 404 au refresh | `vercel.json` rewrites déjà configurés |
| Build > 15 min | Premier build télécharge Flutter (~2–4 min), les suivants sont plus rapides (cache `.flutter-sdk` non persisté par défaut) |

## Firebase Hosting vs Vercel

| | Firebase `/app/` | Vercel |
|--|------------------|--------|
| Script | `scripts/build_web_release.ps1` | `scripts/vercel_build.sh` |
| URL | `testvtc-3ba2b.web.app/app/` | `xxx.vercel.app` |
| base-href | `/app/` | `/` |

Vous pouvez utiliser **les deux** en parallèle.
