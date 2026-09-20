---
name: cybersecurite-dreba-taxi-vtc
description: Expertise cybersécurité appliquée en continu au projet Dréba Taxi VTC (Flutter + Firebase + Google Maps) : règles Firestore/Storage par propriétaire, protection des clés API, sécurisation des Cloud Functions, authentification, données sensibles (localisation, documents chauffeur, wallet/paiement). Utiliser à chaque tâche touchant l'authentification, les règles Firestore/Storage, les clés API, les Cloud Functions, les paiements/wallet, les données personnelles, ou lorsque l'utilisateur demande de sécuriser, auditer ou protéger l'app/le projet.
---

# Cybersécurité Dréba Taxi VTC — Protection Maximale

Objectif : qu'**à chaque changement** touchant l'auth, les données ou les clés, le réflexe sécurité soit systématique — pas seulement quand on le demande explicitement.

## Principes fondamentaux

1. **Ownership avant authentification** : `isAuthenticated()` seul ne suffit jamais sur une donnée personnelle ou financière — il faut vérifier que l'utilisateur est bien le propriétaire de la donnée
2. **Secrets hors du code** : clés API restreintes côté Google Cloud Console, jamais de secret serveur en dur
3. **Vérification systématique** : chaque fonction HTTP publique vérifie l'authentification elle-même
4. **Défense en profondeur** : règles Firestore/Storage + validation client + validation serveur + monitoring

## 🚨 Audit réel constaté (à corriger en priorité)

Ces failles existent **actuellement** dans le projet — les corriger est plus urgent que tout audit théorique :

| Fichier | Problème | Risque |
|---|---|---|
| `firestore.rules` (drivers) | `allow read: if true;` — profils chauffeurs (téléphone, nom) lisibles par tout le monde sans auth | Fuite de données personnelles |
| `firestore.rules` (drivers create) | Création d'un profil chauffeur possible **sans authentification** (juste validation de champs) | Spam / faux profils / injection de données |
| `firestore.rules` (clients, bookings, transactions, clientWallets, walletTransactions, clientTransactions, driverCredits...) | `allow read, write: if isAuthenticated();` — **tout** utilisateur connecté peut lire/écrire les données de **n'importe quel autre** utilisateur | Un client ou chauffeur peut lire/modifier le wallet, les transactions ou les courses de n'importe qui d'autre |
| `firestore.rules` (catch-all `{document=**}`) | Même règle `isAuthenticated()` par défaut sur toute collection non listée explicitement | Toute nouvelle collection sensible est protégée uniquement par la connexion, pas par la propriété |
| `storage.rules` (`clients/**`, `drivers/**`, `admin/**`) | `allow read: if true;` — fichiers (photos, documents) lisibles publiquement par quiconque a l'URL | Exposition de documents d'identité/photos |
| `lib/core/config/google_maps_config.dart`, `lib/core/config/imgbb_config.dart` | ✅ Corrigé : plus de `defaultValue` codée en dur, `String.fromEnvironment('...')` vide par défaut. Voir `dart_define.example.json` + `SECURITE.md` pour le workflow dev/CI. | Résiduel : la clé Maps reste visible dans `android/app/google-services.json` (généré Firebase, ne pas ignorer) et dans l'historique Git — **restriction Google Cloud Console toujours indispensable**, pas seulement le retrait du code |
| `api/_maps_api_key.js`, `scripts/vercel_build.sh` | ⚠️ Pas encore corrigé : fallback codé en dur, volontairement conservé car `GOOGLE_MAPS_API_KEY` n'est pas définie comme variable d'environnement Vercel (voir `DEPLOY-VERCEL.md`) — la retirer sans configurer d'abord cette variable casserait `/api/directions`, `/api/geocode`, `/api/places-autocomplete` et la carte web en prod | Suivre les 3 étapes dans `SECURITE.md` avant de retirer ce fallback |
| `ios/Runner/Info.plist` (`GMSApiKey`) | Clé en dur (fichier `.plist`, hors périmètre strict "Dart ou JS" de la règle) | Même clé, même mitigation : restriction Cloud Console par bundle ID `com.dreba.taxivtc` |
| `functions/index.js` (`createWebBookingOnce`, `onRequest`) | Fonction HTTP publique — `onRequest` n'a **pas** de vérification auth automatique (contrairement à `onCall`) | À vérifier : si aucun contrôle manuel du token, endpoint appelable anonymement |

Voir [reference.md](reference.md) pour des propositions de règles corrigées, collection par collection.

## Règles Firestore par propriétaire (pattern à appliquer)

Remplacer le pattern générique par un pattern basé sur la propriété réelle :

```javascript
// ❌ Pattern actuel (dangereux sur données sensibles)
match /clientWallets/{id} {
  allow read, write: if isAuthenticated();
}

// ✅ Pattern ownership (à généraliser)
match /clientWallets/{id} {
  allow read, write: if isAuthenticated()
    && (request.auth.uid == resource.data.clientId
        || request.auth.uid == request.resource.data.clientId);
}
```

- Si l'identifiant métier n'est pas l'UID Firebase Auth (ex. wallet chauffeur indexé par téléphone, cf. commentaire existant dans `driverWithdrawals`), stocker un champ `ownerUid` fiable à la création et l'utiliser dans la règle plutôt que l'ID de document.
- Pour les collections vraiment partagées (ex. lecture publique des chauffeurs disponibles), séparer les champs publics (nom, dispo, position approx.) des champs privés (téléphone, documents) dans des sous-documents distincts plutôt qu'un `allow read: if true` global.
- Toujours tester une règle modifiée avec l'émulateur Firebase (`firebase emulators:start`) et des règles de test avant `firebase deploy --only firestore:rules`.

## Règles Storage par propriétaire

```javascript
// ❌ Pattern actuel
match /clients/{allPaths=**} {
  allow read: if true;
  allow write: if isAuthenticated();
}

// ✅ Pattern ownership (structure clients/{clientId}/...)
match /clients/{clientId}/{allPaths=**} {
  allow read: if isAuthenticated() && request.auth.uid == clientId;
  allow write: if isAuthenticated() && request.auth.uid == clientId;
}
```

Pour les documents nécessitant une vérification admin (permis chauffeur, KBIS...), ajouter une règle dédiée `allow read: if isAdmin();` avec une fonction `isAdmin()` basée sur un custom claim Firebase Auth, plutôt qu'un accès public ou un accès "tout utilisateur connecté".

## Clés API & Secrets

- **dart-define en production** : pratique déjà documentée dans [`SECURITE.md`](../../../SECURITE.md). `google_maps_config.dart`/`imgbb_config.dart` n'ont plus de `defaultValue` codée en dur (voir `dart_define.example.json`) — reste à faire de même côté Vercel (`api/_maps_api_key.js`, `scripts/vercel_build.sh`) une fois `GOOGLE_MAPS_API_KEY` configurée en variable d'environnement Vercel.
- **Restrictions Google Cloud Console** (indispensable, la clé seule ne protège rien) :
  - Web : restriction par referrer HTTP (domaine Vercel + domaine custom)
  - Android : restriction par package name + empreinte SHA-1
  - iOS : restriction par bundle ID
  - API restrictions : n'activer que Maps JavaScript/SDK, Directions, Geocoding, Places — pas toutes les APIs Google Cloud
- **Rotation** : toute clé ayant fuité dans l'historique git (même supprimée depuis) doit être régénérée, pas seulement remplacée dans le code.
- **Jamais de secret serveur côté client** : les clés Firebase Admin, clés de paiement secrètes, etc. restent uniquement dans Cloud Functions / variables d'environnement serveur, jamais dans `lib/`.

## Cloud Functions

- **`onCall` par défaut** pour toute nouvelle fonction appelée depuis l'app : `context.auth` est vérifié automatiquement par le SDK.
- **`onRequest` = vérification manuelle obligatoire** si l'app doit garder ce type d'endpoint (ex. `createWebBookingOnce`) :

```javascript
const idToken = (req.headers.authorization || '').replace('Bearer ', '');
if (!idToken) return res.status(401).send('Unauthorized');
try {
  const decoded = await admin.auth().verifyIdToken(idToken);
  req.uid = decoded.uid;
} catch (e) {
  return res.status(401).send('Invalid token');
}
```

- **Rate limiting** sur les fonctions publiques (App Check, ou compteur Firestore par IP/UID) pour éviter le spam d'écriture (ex. création de bookings/chauffeurs en boucle).
- **Firebase App Check** : à activer sur Firestore/Functions/Storage pour bloquer les requêtes qui ne viennent pas de l'app officielle (protège aussi contre les clés API copiées).

## Authentification

- **Phone / Google / Apple** (déjà en place selon `AGENTS.md`) : vérifier que chaque provider aboutit à un `uid` stable utilisé partout comme clé d'ownership.
- **Comptes chauffeurs sans auth à la création** : envisager de basculer vers une création authentifiée (même anonyme) dès que possible, pour disposer d'un `request.auth.uid` fiable dans les règles `drivers/{driverId}`.
- **Sessions** : expiration/refresh token gérés par Firebase Auth SDK — ne pas stocker de session parallèle non expirable côté app.

## Données sensibles VTC (RGPD)

- **Localisation temps réel** : ne conserver l'historique précis que le temps nécessaire (course en cours + durée légale de litige), pas indéfiniment.
- **Documents chauffeur** (permis, carte VTC, KBIS) : accès restreint admin uniquement (voir règles Storage ci-dessus), jamais de lien public permanent.
- **Wallet / paiement** : toute écriture doit être ownership-checked (voir section Firestore) ; ne jamais faire confiance à un montant envoyé par le client sans revalidation côté Cloud Function pour les opérations sensibles (crédit, retrait).
- **Logs** : pas de téléphone/email/token FCM/position exacte dans `print`/`debugPrint` — déjà documenté dans [`SECURITE.md`](../../../SECURITE.md), à respecter pour tout nouveau code.

## Checklist — à vérifier avant chaque livraison

### Règles & données

- [ ] Toute règle Firestore/Storage sur donnée personnelle/financière vérifie l'ownership (`request.auth.uid`), pas seulement `isAuthenticated()`
- [ ] Aucun nouveau `allow read: if true` sur des champs privés
- [ ] Règles testées avec l'émulateur avant déploiement

### Clés & secrets

- [ ] Aucune nouvelle clé/API secrète codée en dur
- [ ] Clés API existantes restreintes (referrer/package/bundle ID) dans Google Cloud Console
- [ ] `.env`/secrets absents de l'historique git (voir `.gitignore`)

### Fonctions & auth

- [ ] Nouvelle Cloud Function publique en `onCall`, ou `onRequest` avec vérification manuelle du token
- [ ] Pas de logs contenant des données personnelles

## Application

Pour toute tâche touchant l'auth, les données ou les clés dans ce projet :

1. **Vérifier l'ownership** de la règle Firestore/Storage concernée (pas juste la connexion)
2. **Ne jamais committer** de secret en dur, même en fallback de développement
3. **Vérifier manuellement l'auth** sur toute fonction `onRequest`
4. **Filtrer les données sensibles** des logs et des lectures publiques
5. **Tester** (émulateur Firebase) avant de déployer des règles
6. **Signaler** à l'utilisateur toute faille constatée, même hors du périmètre de la tâche demandée

Rappel : sur une app VTC, les données exposées sont des trajets, des positions, des documents d'identité et de l'argent — le coût d'une règle trop permissive est immédiat et réel, pas théorique.
