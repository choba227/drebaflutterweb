# Vérification config Android – Dreba Taxi VTC

## 1. Package (applicationId)

| Fichier | Valeur | Statut |
|--------|--------|--------|
| `app/build.gradle.kts` | `applicationId = "com.dreba.taxivtc"` | OK |
| `app/build.gradle.kts` | `namespace = "com.dreba.taxivtc"` | OK |
| `app/google-services.json` | `"package_name":"com.dreba.taxivtc"` | OK |

Le package est le même partout : **com.dreba.taxivtc**.  
À utiliser pour la restriction « Applications Android » de ta clé API (package + empreinte SHA-1).

---

## 2. Clé API (Maps + Firebase)

| Usage | Source | Valeur |
|-------|--------|--------|
| **Maps** | `build.gradle.kts` → `manifestPlaceholders["GOOGLE_MAPS_API_KEY"]` → `AndroidManifest.xml` (`com.google.android.geo.API_KEY`) | `AIzaSyDEtdjGN2Qe9xxVZZjZBTdWdhp_o6-jedU` (ou dart-defines / env) |
| **Firebase** | `google-services.json` → `api_key.current_key` | Même clé |

Une seule clé Android pour Maps et Firebase, déjà configurée. Pas besoin de la ressaisir.

---

## 3. SHA-1 (empreintes pour Firebase / Google)

Dans ton `google-services.json`, une empreinte est déjà enregistrée :
- **certificate_hash** (SHA-1) : `cda57cb9fbbf47f7bde8b3135bd1857f36333063`

**Clé de téléversement Play (release actuelle)** :
- Fichier : `/opt/cursor/artifacts/play-store-release/upload-keystore.jks`
- Alias : `dreba`
- SHA-1 : `6B:F5:B7:03:3D:E5:DF:C1:BF:75:DD:E9:7D:1E:BC:0F:71:8C:04:01`

Tu dois avoir **au moins** :
- le SHA-1 du **keystore debug** (pour les builds `flutter run` / debug),
- le SHA-1 de cette **clé release** dans Firebase (app Android `com.dreba.taxivtc`) pour Google Sign-In et Phone Auth.

### Récupérer les SHA-1

Dans un terminal, à la racine du projet Flutter :

```bash
cd "drebaflutter/Dreba Taxi VTC"
flutter build apk --debug
```

Puis dans `android` :

```bash
cd android
./gradlew signingReport
```

(Linux/macOS) ou sous Windows :

```bash
cd android
.\gradlew.bat signingReport
```

Dans la sortie, repère les blocs **Variant: debug** et **Variant: release** et note les valeurs **SHA1**.

### Où les ajouter

1. **Firebase** : [Console Firebase](https://console.firebase.google.com) → ton projet **testvtc-3ba2b** → ⚙️ Paramètres du projet → onglet **Général** → section **Vos applications** → ton app Android → **Empreintes de certificat SHA**. Ajoute chaque SHA-1 (debug et release si tu publies).
2. **Google Cloud (clé API)** : Si ta clé est restreinte par « Applications Android », ajoute la même empreinte SHA-1 + package `com.dreba.taxivtc` pour chaque environnement (debug/release).

---

## Résumé

- **Package** : cohérent (`com.dreba.taxivtc`).
- **Clé API** : une seule clé pour Maps + Firebase, déjà en place (Maps via manifest, Firebase via `google-services.json`).
- **SHA-1** : vérifier dans Firebase (et éventuellement Google Cloud) que les empreintes **debug** et **release** sont bien ajoutées ; utiliser `./gradlew signingReport` pour les obtenir.

Après avoir ajouté les SHA-1 si besoin, tu peux lancer l’app et tester carte + auth.
