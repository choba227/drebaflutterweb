# Configurer les domaines Vercel — Firebase & Google Cloud

Projet Firebase : **testvtc-3ba2b**  
App web Flutter : déployée sur **Vercel** (`drebaflutterweb`).

Remplacez `VOTRE-PROJET` par le nom réel affiché dans Vercel (ex. `dreba-taxi-vtc` → URL `https://dreba-taxi-vtc.vercel.app`).

---

## Étape 0 — Retrouver votre URL Vercel

1. [vercel.com](https://vercel.com) → votre projet lié à **drebaflutterweb**
2. Onglet **Deployments** → ouvrir le dernier déploiement **Ready**
3. Copier l’URL, par exemple : `https://dreba-taxi-vtc.vercel.app`
4. Le **domaine** à enregistrer partout est : `dreba-taxi-vtc.vercel.app` (sans `https://`)

Si vous ajoutez un domaine perso (ex. `app.dreba.ne`), répétez les étapes pour ce domaine aussi.

---

## 1. Firebase — domaines autorisés (Auth)

Oblatoire pour connexion téléphone, Google, etc. Sans cela : erreur `auth/unauthorized-domain`.

| Étape | Action |
|-------|--------|
| 1 | Ouvrir [console.firebase.google.com](https://console.firebase.google.com) |
| 2 | Projet **testvtc-3ba2b** |
| 3 | Menu **Build** → **Authentication** |
| 4 | Onglet **Settings** (Paramètres) / roue dentée |
| 5 | Section **Authorized domains** (Domaines autorisés) |
| 6 | **Add domain** → saisir **exactement** : `dreba-taxi-vtc.vercel.app` |
| 7 | Si domaine perso : ajouter aussi `app.dreba.ne` (exemple) |
| 8 | **Save** |

Déjà présents par défaut (ne pas supprimer) :

- `localhost`
- `testvtc-3ba2b.firebaseapp.com`
- `testvtc-3ba2b.web.app`

> **Note :** Firebase **n’accepte pas** les wildcards du type `*.vercel.app`. Chaque URL de preview Vercel (`xxx-git-branche-xxx.vercel.app`) doit être ajoutée **à la main** si vous testez dessus. Pour la prod, le domaine principal `.vercel.app` suffit.

### Firestore & Storage

- **Firestore** : pas de liste « domaines » ; les **règles** (`firestore.rules`) contrôlent l’accès.
- **Storage** : idem via `storage.rules`.
- Aucune config domaine supplémentaire pour le web client.

---

## 2. Google Cloud — clé API Maps (carte + géocodage)

La clé utilisée dans l’app est celle de `web/index.html` / `GOOGLE_MAPS_API_KEY` (projet lié à Firebase).

| Étape | Action |
|-------|--------|
| 1 | [console.cloud.google.com](https://console.cloud.google.com) |
| 2 | Sélectionner le projet **testvtc-3ba2b** (ou le projet lié à votre clé Maps) |
| 3 | **APIs & Services** → **Credentials** (Identifiants) |
| 4 | Cliquer sur la clé API **Browser** / **Web** utilisée par Flutter Web |
| 5 | **Application restrictions** → **HTTP referrers (web sites)** |
| 6 | **Add an item** et ajouter **une ligne par referrer** : |

```
https://dreba-taxi-vtc.vercel.app/*
https://*.vercel.app/*
http://localhost/*
http://127.0.0.1/*
https://testvtc-3ba2b.web.app/*
https://testvtc-3ba2b.firebaseapp.com/*
```

| 7 | **API restrictions** → limiter aux APIs utiles (recommandé) : |
|     | - Maps JavaScript API |
|     | - Geocoding API |
|     | - Directions API |
|     | - Places API (si autocomplete adresses) |
| 8 | **Save** — attendre **2 à 5 minutes** avant de retester |

Carte grise ou « This page can't load Google Maps » → referrer manquant ou API non activée.

### Activer les APIs (si pas déjà fait)

**APIs & Services** → **Library** → rechercher et **Enable** :

- Maps JavaScript API
- Geocoding API
- Directions API

---

## 3. Google Cloud — connexion Google (optionnel)

Si les clients se connectent avec **Google** :

| Étape | Action |
|-------|--------|
| 1 | **APIs & Services** → **Credentials** |
| 2 | **OAuth 2.0 Client IDs** → client type **Web application** |
| 3 | **Authorized JavaScript origins** → **Add URI** : |

```
https://dreba-taxi-vtc.vercel.app
http://localhost
http://localhost:5000
```

| 4 | **Authorized redirect URIs** (si utilisé) : |

```
https://dreba-taxi-vtc.vercel.app
https://testvtc-3ba2b.firebaseapp.com/__/auth/handler
```

| 5 | Copier le **Client ID** (`xxx.apps.googleusercontent.com`) |
| 6 | Vercel → projet → **Settings** → **Environment Variables** |

| Nom | Valeur | Environnements |
|-----|--------|----------------|
| `GOOGLE_SIGNIN_CLIENT_ID` | votre Client ID | Production, Preview, Development |

| 7 | **Redeploy** le projet Vercel après avoir ajouté la variable |

---

## 4. Vercel — variables d’environnement (optionnel)

Par défaut, `lib/core/config/firebase_options.dart` contient déjà les valeurs **testvtc-3ba2b**. Pour les surcharger :

**Settings** → **Environment Variables** :

| Variable | Exemple |
|----------|---------|
| `FIREBASE_WEB_API_KEY` | `AIzaSy...` |
| `FIREBASE_WEB_APP_ID` | `1:586452104652:web:...` |
| `FIREBASE_WEB_AUTH_DOMAIN` | `testvtc-3ba2b.firebaseapp.com` |
| `FIREBASE_WEB_PROJECT_ID` | `testvtc-3ba2b` |
| `FIREBASE_WEB_STORAGE_BUCKET` | `testvtc-3ba2b.firebasestorage.app` |
| `FIREBASE_WEB_MESSAGING_SENDER_ID` | `586452104652` |
| `FIREBASE_WEB_MEASUREMENT_ID` | `G-...` |
| `GOOGLE_MAPS_API_KEY` | clé Maps (si build injecte la clé) |

Puis **Deployments** → dernier déploiement → **⋯** → **Redeploy**.

---

## 5. Site vitrine testvtc — lien vers l’app

Dans `testvtc/index.html`, bouton « Utiliser l’app en ligne » :

```html
<a href="https://dreba-taxi-vtc.vercel.app" target="_blank" rel="noopener">
  Utiliser l'app en ligne (iPhone / PC)
</a>
```

Firebase Hosting (alternative) : `https://testvtc-3ba2b.web.app/app/`

---

## Checklist rapide

- [ ] URL Vercel prod notée (`xxx.vercel.app`)
- [ ] Domaine ajouté dans **Firebase → Authentication → Authorized domains**
- [ ] Referrers Maps ajoutés sur la **clé API** Google Cloud
- [ ] Maps JavaScript + Geocoding API activées
- [ ] (Si Google Sign-In) Origines OAuth + variable `GOOGLE_SIGNIN_CLIENT_ID` sur Vercel
- [ ] Redeploy Vercel après changement de variables
- [ ] Test en navigation privée : login + carte + « Réserver une course »

---

## Dépannage

| Message / symptôme | Cause probable | Action |
|--------------------|----------------|--------|
| `auth/unauthorized-domain` | Domaine Vercel absent dans Firebase Auth | Ajouter `xxx.vercel.app` (étape 1) |
| Carte blanche / grise | Referrer ou API Maps | Étapes 2 + activer APIs |
| `RefererNotAllowedMapError` | Referrer HTTP manquant | Ajouter `https://xxx.vercel.app/*` |
| Connexion Google échoue | OAuth origins | Étape 3 |
| Preview Vercel ne marche pas | Sous-domaine preview non listé | Ajouter ce sous-domaine exact dans Firebase Auth |

---

## Alignement des dépôts

- **Source de vérité app Flutter :** `drebaflutterweb`
- **Copie synchronisée :** `testvtc/drebaflutter/Dreba Taxi VTC` (voir `SYNC-DREBAFLUTTER.md`)
