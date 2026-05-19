# Guide : éviter les problèmes de compilation et de permissions

## 1. Vérifier la compilation

À faire **avant chaque commit** ou **après un `git pull`** :

```bash
cd "drebaflutter/Dreba Taxi VTC"

# Récupérer les dépendances
flutter pub get

# Vérifier le code (erreurs et avertissements)
flutter analyze --no-fatal-infos

# (Optionnel) Build web pour détecter les erreurs à la compilation
flutter build web --no-tree-shake-icons
```

- Si `flutter analyze` affiche des erreurs, les corriger avant de pousser.
- En cas d’erreur sur `NetworkTileProvider` dans `modern_map_widget.dart` : supprimer la ligne `tileProvider: NetworkTileProvider(),` dans le `TileLayer` (le défaut de `flutter_map` suffit).

---

## 2. Permissions Firestore (permission-denied)

### Règles : toujours redéployer après modification

Dès que vous modifiez `firestore.rules` à la **racine du dépôt** (pas dans le dossier Flutter) :

```bash
# À la racine du projet (où se trouvent firebase.json et firestore.rules)
firebase deploy --only firestore:rules
```

Sans ce déploiement, les changements ne sont **pas** appliqués dans Firebase.

### Vérifier que les règles couvrent bien les opérations

| Opération           | Collection   | Règle actuelle |
|---------------------|-------------|-----------------|
| Annuler une course  | `bookings`  | `update` si `status` ∈ `['cancelled',...]` |
| Terminer une course | `bookings`  | `update` si `status` ∈ `['completed',...]` |
| Mise à jour chauffeur (currentBookingId, isOccupied) | `drivers` | `update` sans toucher `driverId` ni invalider les champs validés |

En cas de **permission-denied** après déploiement :

1. Ouvrir la [Console Firebase](https://console.firebase.google.com) → **Firestore** → **Règles**.
2. Vérifier que la version déployée correspond à votre `firestore.rules` local.
3. Tester avec le **simulateur de règles** (onglet Règles) : écrire une requête type `update` sur `bookings/{id}` avec `{status: 'cancelled', updatedAt: ...}`.

---

## 3. google-services.json (Android)

### Pour qu’il ne disparaisse plus

- Le fichier **n’est plus ignoré** par `.gitignore` (ligne commentée).
- **Commiter** le fichier pour qu’il soit versionné :

  ```bash
  git add "drebaflutter/Dreba Taxi VTC/android/app/google-services.json"
  git commit -m "chore(android): versionner google-services.json"
  ```

- Éviter `git clean -fdx` à la racine du dépôt : cela supprime aussi les fichiers non suivis.

### Si vous ne voulez pas le versionner

1. Décommenter dans `.gitignore` :  
   `# **/google-services.json` → `**/google-services.json`
2. Garder une copie de sauvegarde (ex. `google-services.json.backup`) hors du dépôt.
3. Après un `git clone` ou si le fichier a été supprimé, recopier :

   ```bash
   copy chemin\vers\google-services.json.backup "drebaflutter\Dreba Taxi VTC\android\app\google-services.json"
   ```

- Ou régénérer avec FlutterFire (si configuré) :

  ```bash
  cd "drebaflutter/Dreba Taxi VTC"
  dart run flutterfire_cli:flutterfire configure
  ```

---

## 4. Authentification Firebase (auth anonyme / signUp 400)

Si vous voyez :

- `This operation is restricted to administrators only`
- `signUp` en 400

À faire dans la [Console Firebase](https://console.firebase.google.com) :

1. **Authentication** → **Sign-in method**
2. Activer **Anonymous** si l’app utilise l’auth anonyme.
3. Vérifier les **domaines autorisés** (onglet **Settings** / **Authorized domains**) pour le web : `localhost` et votre domaine de prod doivent être listés.

---

## 5. Carte (tuiles, MapController)

- Les tuiles **CartoCDN** ont été remplacées par **OpenStreetMap** pour éviter `ERR_SSL_PROTOCOL_ERROR` sur le web.
- En cas de nouveau problème de tuiles : remplacer `urlTemplate` dans les `TileLayer` par une autre source (ex. `https://tile.openstreetmap.org/{z}/{x}/{y}.png` ou un fournisseur qui exige une clé).
- L’erreur **MapController pas encore prêt** est gérée dans `track_booking_page.dart` (vérification `_mapReady` et `try/catch` autour des `move`). Si elle apparaît ailleurs, appliquer la même logique (attendre un `addPostFrameCallback` ou le premier `onMapReady` avant d’utiliser le `MapController`).

---

## 6. Checklist avant une release / mise en production

- [ ] `flutter pub get` + `flutter analyze` sans erreur
- [ ] `flutter build web` et `flutter build apk` (ou `appbundle`) OK
- [ ] `firebase deploy --only firestore:rules` si `firestore.rules` a changé
- [ ] `google-services.json` présent dans `android/app/` (et committé si vous le versionnez)
- [ ] Auth : méthode anonyme (ou autre) activée et domaines autorisés configurés
- [ ] Tester annulation et terminaison de course (client et chauffeur) après déploiement des règles

---

## 7. En cas de blocage

1. **Compilation** : `flutter clean` puis `flutter pub get` et `flutter run` (ou `flutter build web`).
2. **Firestore** : vérifier les **index composés** si une requête échoue (l’erreur indique souvent le lien pour créer l’index).
3. **Permissions** : utiliser le **simulateur de règles** dans la console Firestore pour reproduire la requête qui échoue.
