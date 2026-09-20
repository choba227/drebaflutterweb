# Référence détaillée — Audit sécurité Dréba Taxi VTC

> Complète [SKILL.md](SKILL.md). Détail collection par collection de `firestore.rules`, proposition de règles corrigées, et étapes de mise en œuvre (émulateur, App Check).

## 1. Audit complet `firestore.rules` (état au moment de l'audit)

| Collection | Règle actuelle | Champ propriétaire suggéré | Risque si non corrigé |
|---|---|---|---|
| `clients/{clientId}` | `isAuthenticated()` | `clientId` == `request.auth.uid` | Un client lit/modifie le profil d'un autre client |
| `drivers/{driverId}` | `read: true`, `create` sans auth | `driverId` == `request.auth.uid` (après passage à création authentifiée) | Fuite de données chauffeur, faux profils |
| `bookings/{bookingId}` | `isAuthenticated()` | `clientId`/`driverId` du booking == `request.auth.uid` | Un utilisateur modifie la course d'un autre |
| `transactions/{id}` | `isAuthenticated()` | `clientId` ou `driverId` associé | Lecture/modification de transactions tierces |
| `driverCredits/{id}` | `isAuthenticated()` | `driverId` == `request.auth.uid` | Crédit chauffeur manipulable par un tiers |
| `clientWallets/{id}` | `isAuthenticated()` | `clientId` == `request.auth.uid` | Solde wallet manipulable par un tiers |
| `walletTransactions/{id}` | `isAuthenticated()` | `clientId`/`driverId` associé | Historique financier exposé/modifiable |
| `clientTransactions/{id}` | `isAuthenticated()` | `clientId` == `request.auth.uid` | Idem |
| `driverWithdrawals/{id}` | `isAuthenticated()` + check `status` | `driverId` (déjà un commentaire notant que l'ID ≠ UID) | Retrait manipulable si l'UID n'est pas vérifié |
| `rechargeCodes/{id}`, `rechargeRequests`, `driverRechargeRequests` | `isAuthenticated()` | `clientId`/`driverId` associé | Codes de recharge lisibles/modifiables par un tiers |
| `contactMessages/{id}` | `create` validé, `read/update/delete` = `isAuthenticated()` | `authorId` == `request.auth.uid` pour update/delete ; lecture réservée admin | N'importe quel utilisateur lit/modifie les messages de support d'un autre |
| `supportThreads/{userId}/messages` | `isAuthenticated()` | `userId` == `request.auth.uid` (déjà dans le path, à exploiter) | Un utilisateur lit les messages de support d'un autre |
| `clientNotifications/{clientId}/items`, `driverNotifications/{driverId}/items` | `isAuthenticated()` | `clientId`/`driverId` du path == `request.auth.uid` | Notifications d'un autre utilisateur lisibles |
| `securityAlerts`, `securityBlacklist`, `fraudAttempts`, `adminNotifications` | `isAuthenticated()` | Réservé à un rôle admin (custom claim) | N'importe quel compte peut lire/altérer les données de sécurité/anti-fraude elles-mêmes |
| Catch-all `{document=**}` | `isAuthenticated()` | — | Toute nouvelle collection future hérite du même défaut trop permissif |

> Note : `referralConfig`/`referrals` ont déjà une validation de champs plus poussée (bonne pratique existante à répliquer ailleurs).

## 2. Proposition de règle admin (custom claim)

```javascript
function isAdmin() {
  return isAuthenticated() && request.auth.token.admin == true;
}
```

Custom claim à définir côté serveur (Cloud Function admin) :

```javascript
await admin.auth().setCustomUserClaims(uid, { admin: true });
```

À utiliser pour `securityAlerts`, `securityBlacklist`, `fraudAttempts`, `adminNotifications`, et la lecture des documents d'identité chauffeur.

## 3. Storage — proposition complète

```javascript
rules_version = '2';
service firebase.storage {
  match /b/{bucket}/o {
    function isAuthenticated() { return request.auth != null; }
    function isOwner(uid) { return isAuthenticated() && request.auth.uid == uid; }
    function isAdmin() { return isAuthenticated() && request.auth.token.admin == true; }

    // Documents chauffeur : privés, admin uniquement en lecture
    match /drivers/{driverId}/documents/{allPaths=**} {
      allow read: if isOwner(driverId) || isAdmin();
      allow write: if isOwner(driverId);
    }

    // Photo publique chauffeur (avatar affiché aux clients) : lecture publique OK, écriture propriétaire
    match /drivers/{driverId}/avatar/{allPaths=**} {
      allow read: if true;
      allow write: if isOwner(driverId);
    }

    match /clients/{clientId}/{allPaths=**} {
      allow read, write: if isOwner(clientId);
    }

    match /admin/{allPaths=**} {
      allow read, write: if isAdmin();
    }

    match /{allPaths=**} {
      allow read, write: if isAuthenticated();
    }
  }
}
```

Cela suppose de réorganiser l'arborescence Storage (séparer documents privés et avatar public par sous-dossier) — à faire progressivement, pas en un seul déploiement, pour ne pas casser les chemins déjà utilisés côté app.

## 4. Vérification manuelle du token sur `onRequest`

`functions/index.js` — `createWebBookingOnce` (`functions.https.onRequest`) n'a pas de contexte `context.auth` automatique. Si l'endpoint doit rester public (ex. réservation web sans compte), limiter le risque autrement :

- **App Check** sur la fonction (`enforceAppCheck: true` dans les options) pour s'assurer que l'appel vient bien de l'app/site officiel.
- **Rate limiting applicatif** : compteur Firestore par IP ou par device, avec seuil et fenêtre glissante.
- **Validation stricte du payload** (déjà en partie présente ailleurs, ex. `contactMessages`) : tous les champs attendus, types vérifiés, tailles bornées.

Si l'endpoint est censé nécessiter un compte (client connecté) :

```javascript
exports.createWebBookingOnce = functions.https.onRequest(async (req, res) => {
  const idToken = (req.headers.authorization || '').replace('Bearer ', '');
  if (!idToken) return res.status(401).send('Unauthorized');
  let decoded;
  try {
    decoded = await admin.auth().verifyIdToken(idToken);
  } catch (e) {
    return res.status(401).send('Invalid token');
  }
  // decoded.uid disponible ici, à utiliser pour valider le clientId du booking
  // ... reste de la logique existante ...
});
```

## 5. Tester les règles avant déploiement

```bash
firebase emulators:start --only firestore,storage
```

Écrire des tests de règles (`@firebase/rules-unit-testing`) couvrant au minimum :
- Un utilisateur A ne peut pas lire/écrire les documents d'un utilisateur B sur les collections financières
- Une collection admin-only refuse un utilisateur non-admin
- Les champs requis/validés à la création sont toujours vérifiés

Déployer ensuite collection par collection si possible plutôt qu'un remplacement complet de `firestore.rules`, pour limiter le risque de régression fonctionnelle.

## 6. Durcissement client Flutter (complémentaire)

- **flutter_secure_storage** pour tout token/session persistée localement (pas `shared_preferences` en clair pour du sensible).
- **Obfuscation** : `flutter build --obfuscate --split-debug-info=...` pour les builds mobiles de production.
- **Certificate pinning** : optionnel, à évaluer si l'app manipule des paiements directement côté client (sinon la sécurité Firestore/Functions prime).
- **App Check côté Flutter** : package `firebase_app_check`, à initialiser au démarrage (Play Integrity Android, App Attest iOS, reCAPTCHA v3 web).

## 7. Firebase App Check — mise en œuvre rapide

1. Activer App Check dans la console Firebase pour Firestore, Storage, Functions.
2. Ajouter `firebase_app_check` au `pubspec.yaml`.
3. Initialiser avant tout accès Firestore :

```dart
await FirebaseAppCheck.instance.activate(
  androidProvider: AndroidProvider.playIntegrity,
  appleProvider: AppleProvider.appAttest,
  webProvider: ReCaptchaV3Provider('site-key'),
);
```

4. Garder un mode "debug provider" pour le développement local (sinon les builds de dev sont bloqués).
