# Configurer les domaines Vercel — Firebase & Google Cloud

Projet Firebase : **testvtc-3ba2b**  
App Flutter Web : dépôt **drebaflutterweb** → Vercel.

Remplacez `VOTRE-PROJET` par le nom réel affiché dans Vercel (ex. `dreba-vtc`, `drebaflutterweb`).

---

## Avant de commencer : récupérer vos URLs

1. [vercel.com](https://vercel.com) → votre projet **drebaflutterweb**
2. Notez l’URL de production, par exemple :
   - `https://dreba.vercel.app` (domaine actuel)
   - ou `https://dreba-vtc.vercel.app` selon le projet Vercel
3. (Optionnel) Chaque **preview** a une URL du type :
   - `https://drebaflutterweb-git-branche-xxx.vercel.app`
4. (Optionnel) Domaine perso : `https://app.dreba.ne`

Vous ajouterez **chaque URL utilisée** (sans `https://` dans Firebase Auth — voir ci-dessous).

---

## 1. Firebase — domaines autorisés (Auth)

Sans cette étape : erreur **`auth/unauthorized-domain`** à la connexion.

### Étapes

1. Ouvrir [Firebase Console](https://console.firebase.google.com/)
2. Projet **testvtc-3ba2b**
3. Menu **Build** → **Authentication**
4. Onglet **Settings** (Paramètres) → section **Authorized domains**
5. **Add domain** et ajouter **un domaine par ligne** (pas de `https://`, pas de `/`) :

| À ajouter | Exemple |
|-----------|---------|
| Domaine Vercel production | `dreba.vercel.app` (ou votre domaine Vercel exact) |
| Domaine personnalisé (si configuré) | `app.dreba.ne` |
| **Site vitrine + admin** | `taxidrive.org` |
| Local (souvent déjà présent) | `localhost` |

**Important :** Firebase **n’accepte pas** les wildcards (`*.vercel.app`).  
Pour les déploiements **preview**, ajoutez le domaine exact affiché par Vercel, ou utilisez un **domaine personnalisé** stable pour tous les environnements.

6. **Save** — effet en général **immédiat** (rechargez la page web en navigation privée).

### Vérification

- Ouvrir l’app Vercel → connexion téléphone / Google
- Console navigateur : plus de `unauthorized-domain`

---

## 1bis. Phone Auth web (OTP / reCAPTCHA)

Sans domaine autorisé **ou** avec un reCAPTCHA invisible bloqué par Flutter, l’OTP web échoue (`captcha-check-failed` / `invalid-app-credential`).

### Checklist

1. Firebase Console → **Authentication** → **Settings** → **Authorized domains**  
   Ajoutez exactement le host utilisé (ex. `dreba.vercel.app`, `localhost`, `taxidrive.org`).
2. Authentication → **Sign-in method** → **Phone** activé.
3. L’app affiche un reCAPTCHA **visible** dans `#recaptcha-container` (bas de l’écran) : l’utilisateur doit cocher « Je ne suis pas un robot ».
4. Si échec persistant : navigation privée, désactiver bloqueurs de pubs / scripts Google (`www.google.com/recaptcha`).

Voir aussi `lib/core/services/firebase_auth_service.dart` (`_sendPhoneOtpWeb`).

---

## 2. Google Cloud — connexion Google (OAuth Web)

Uniquement si vous utilisez **« Continuer avec Google »** sur le web.

### 2.1 Trouver le bon projet Google

1. [Google Cloud Console](https://console.cloud.google.com/)
2. Sélecteur de projet en haut → choisir le projet lié à Firebase **testvtc-3ba2b**  
   (souvent même ID ou nom « Firebase app »)

### 2.2 Client OAuth « Web »

1. **APIs & Services** → **Credentials** (Identifiants)
2. Section **OAuth 2.0 Client IDs**
3. Ouvrir le client de type **Web application** (celui utilisé par Firebase / Flutter web)  
   - Sinon : **Create Credentials** → **OAuth client ID** → Application type **Web application**

### 2.3 Origines JavaScript autorisées

Dans **Authorized JavaScript origins**, ajouter (avec `https://`) :

```
https://dreba-vtc.vercel.app
https://app.dreba.ne
https://taxidrive.org
http://localhost
http://localhost:3000
```

Pour chaque URL de **preview** Vercel que vous testez, ajoutez aussi :

```
https://dreba-vtc-git-ma-branche-xxx.vercel.app
```

### 2.4 URI de redirection (si demandé)

Firebase gère souvent la redirection. Si vous avez un champ **Authorized redirect URIs**, ajoutez au minimum :

```
https://testvtc-3ba2b.firebaseapp.com/__/auth/handler
```

(Copié depuis Firebase → Authentication → Sign-in method → Google → configuration.)

### 2.5 Variable sur Vercel (recommandé)

Vercel → projet → **Settings** → **Environment Variables** :

| Nom | Valeur |
|-----|--------|
| `GOOGLE_SIGNIN_CLIENT_ID` | `xxxxx.apps.googleusercontent.com` (ID client Web OAuth) |

Cochez **Production**, **Preview**, **Development** → **Redeploy**.

---

## 3. Google Cloud — Google Maps (carte + géocodage)

Sans cette étape : carte grise, autocomplete adresses vide.

### 3.1 APIs à activer

**APIs & Services** → **Library** → activer :

- **Maps JavaScript API**
- **Places API** (autocomplete)
- **Geocoding API** (adresses)
- **Directions API** (itinéraires, si utilisé)

### 3.2 Clé API Maps (⚠️ pas la clé Firebase)

**Erreur fréquente :** sur Vercel, `GOOGLE_MAPS_API_KEY` a été remplie avec la même valeur que `FIREBASE_WEB_API_KEY` (`AIzaSyBavv...`). Cette clé sert à **Firebase**, pas à la carte. La carte reste grise même si le domaine est autorisé sur une autre clé.

| Usage | Clé (projet testvtc-3ba2b) |
|-------|----------------------------|
| Firebase / Auth web | `AIzaSyBavvSTTFFCODF8_YLVVsfKaXgJXhbv3PA` → variable `FIREBASE_WEB_API_KEY` uniquement |
| **Google Maps** (carte, Places, Directions) | `AIzaSyDEtdjGN2Qe9xxVZZjZBTdWdhp_o6-jedU` → variable `GOOGLE_MAPS_API_KEY` |

**Vercel** → Settings → Environment Variables :

- `GOOGLE_MAPS_API_KEY` = clé Maps ci-dessus (pas la clé Firebase)
- Puis **Redeploy** (navigation privée pour tester)

Vérification rapide : ouvrir `https://dreba.vercel.app/index.html` → la balise script Maps doit contenir `AIzaSyDEtdj...`, **pas** `AIzaSyBavv...`.

1. **Credentials** → ouvrir la clé **Maps** (`AIzaSyDEtdj...`, pas `AIzaSyBavv...`)

2. Cliquer sur la clé → **Application restrictions** :

   - Choisir **HTTP referrers (web sites)**

3. **Website restrictions** — ajouter :

```
https://dreba.vercel.app/*
https://dreba-vtc.vercel.app/*
https://taxidrive.org/*
https://*.vercel.app/*
https://testvtc-3ba2b.web.app/*
https://testvtc-3ba2b.firebaseapp.com/*
http://localhost/*
http://127.0.0.1/*
```

Ajoutez **exactement** le domaine affiché dans la barre d’adresse du navigateur (avec `https://` et `/*` à la fin).

`https://*.vercel.app/*` couvre la plupart des previews Vercel (autorisé côté **Maps**, contrairement à Firebase Auth).

4. **API restrictions** (recommandé) : limiter à Maps JavaScript, Places, Geocoding, Directions.

5. **Save** — attendre **1 à 5 minutes** avant de retester.

### 3.3 Facturation

Google Maps exige un **compte de facturation** actif sur le projet GCP (crédit gratuit possible).

---

## 4. Vercel — rappel projet Flutter

| Paramètre | Valeur |
|-----------|--------|
| Repo | `drebaflutterweb` |
| Root Directory | `drebaflutter/Dreba Taxi VTC` **ou** racine repo si `vercel.json` à la racine |
| Build | `bash scripts/vercel_build.sh` (défini dans `vercel.json`) |
| Output | `build/web` (ou chemin dans `vercel.json` racine) |

Après chaque push : **Deployments** → attendre **Ready** → tester en navigation privée.

---

## 5. Lier le site vitrine (testvtc)

Dans `testvtc/index.html`, bouton « Utiliser l’app en ligne » :

```html
<a href="https://dreba-vtc.vercel.app" target="_blank" rel="noopener">
  Utiliser l'app en ligne (iPhone / PC)
</a>
```

Firebase Hosting (optionnel) : `https://testvtc-3ba2b.web.app/app/` — ajouter aussi `testvtc-3ba2b.web.app` dans Auth + Maps si vous l’utilisez.

---

## 6. Checklist rapide

- [ ] URL Vercel notée
- [ ] Firebase Auth → **Authorized domains** → `xxx.vercel.app` (+ `taxidrive.org` si admin vitrine)
- [ ] Google OAuth → **JavaScript origins** → `https://xxx.vercel.app`
- [ ] Google Maps → **HTTP referrers** → `https://xxx.vercel.app/*` et `https://*.vercel.app/*`
- [ ] APIs Maps / Places / Geocoding activées
- [ ] Redéploiement Vercel fait après variables d’env.
- [ ] Test : login + « Réserver une course » + carte

---

## 7. Dépannage

| Symptôme | Action |
|----------|--------|
| `auth/unauthorized-domain` | Domaine exact manquant dans Firebase Auth (pas de `*`) |
| `auth/requests-from-referer-https://taxidrive.org-are-blocked` | Ajouter `taxidrive.org` dans Firebase Auth → **Authorized domains** (console Firebase, pas GCP OAuth seul) |
| Google Sign-In bloqué | Origines JavaScript OAuth + `GOOGLE_SIGNIN_CLIENT_ID` sur Vercel |
| Carte grise | Referrers Maps + APIs activées + facturation GCP |
| 404 au refresh | `vercel.json` rewrites (déjà dans le repo) |
| Firestore assertion failed (web) | Redéployer dernière version (correctifs bannières / persistance) |
| `sw.js` — Failed to convert value to 'Response' | Copier `site-assets/sw.js` à la racine du repo **testvtc**, redéployer Firebase Hosting, vider le cache navigateur |

Guide déploiement : `drebaflutter/Dreba Taxi VTC/DEPLOY-VERCEL.md`
