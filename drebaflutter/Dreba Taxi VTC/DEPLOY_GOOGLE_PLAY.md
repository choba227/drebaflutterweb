# Déploiement Dréba VTC sur Google Play

## 1. Créer le keystore de release

Si vous n'avez pas encore de keystore, créez-en un :

**Option A – Script (recommandé)**  
À la racine du projet :
```powershell
.\android\create_keystore.ps1
```
Puis copiez `android/key.properties.example` en `android/key.properties` et renseignez les mots de passe.

**Option B – Commande manuelle**
```powershell
keytool -genkey -v -keystore android/upload-keystore.jks -keyalg RSA -keysize 2048 -validity 10000 -alias dreba
```

- **Ne perdez jamais ce fichier ni les mots de passe** – sans eux, vous ne pourrez plus mettre à jour l'app sur le Play Store.
- Sauvegardez le keystore et les mots de passe en lieu sûr.

---

## 2. Configurer la signature release

1. Copiez le fichier d'exemple :
   ```
   android/key.properties.example  →  android/key.properties
   ```

2. Modifiez `android/key.properties` avec vos valeurs :
   ```properties
   storePassword=votre_mot_de_passe_keystore
   keyPassword=votre_mot_de_passe_cle
   keyAlias=dreba
   storeFile=../upload-keystore.jks
   ```

3. Placez `upload-keystore.jks` dans le dossier `android/` (ou utilisez le script `android/create_keystore.ps1` qui le crée au bon endroit). (ou ajustez le chemin `storeFile`).

4. **Ne committez jamais** `key.properties` ni `*.jks` (déjà dans `.gitignore`).

---

## 2.1 Firebase et package name (com.dreba.taxivtc)

L’app utilise le package **`com.dreba.taxivtc`**. Les fichiers `android/app/google-services.json` et `android/google-services.json` ont été mis à jour avec ce package pour que le build release réussisse.

- **Si vous utilisez Google Sign-In** : dans [Firebase Console](https://console.firebase.google.com) → votre projet → Paramètres du projet → **Vos applications**, ajoutez une application Android avec le package **`com.dreba.taxivtc`** (ou modifiez l’app existante). Ajoutez l’empreinte **SHA-1** de votre keystore release (commande : `keytool -list -v -keystore android/upload-keystore.jks -alias dreba`), puis téléchargez à nouveau **google-services.json** et remplacez celui dans `android/app/` si besoin.

---

## 3. Générer l'App Bundle (AAB)

Google Play exige le format **App Bundle** (.aab), pas l'APK.

**Script tout-en-un (recommandé)** — double-clic ou terminal :

```powershell
cd "Dreba Taxi VTC"
.\build_play_store.bat
```

Ou manuellement :

```powershell
.\scripts\setup_play_signing.ps1          # première fois uniquement
.\scripts\build_play_store.ps1 -SkipClean
```

Le fichier généré :

```
build/app/outputs/bundle/release/app-release.aab
```

**Version actuelle** : voir `pubspec.yaml` (`version: x.y.z+code`). Incrémentez le `+code` à chaque upload Play Store.

---

## 4. Play Console – Configuration initiale

### 4.1 Créer / accéder au compte

- [play.google.com/console](https://play.google.com/console)
- Frais uniques d'inscription développeur : 25 USD

### 4.2 Créer l'application

1. **Créer une application** → Nom : **Dréba VTC**
2. Type : Application
3. Catégorie : Transport / Voyage

### 4.3 Informations requises (tableau de bord)

| Section | À remplir |
|--------|-----------|
| **Fiche Play Store** | Titre, description courte/longue, captures d'écran |
| **Politique de confidentialité** | URL publique obligatoire (ex. `https://votresite.com/confidentialite`). L'app contient une page Paramètres → Mentions légales → Politique de confidentialité ; pour le formulaire Play, fournir un lien web accessible. |
| **Conditions d'utilisation** | URL publique (ex. `https://votresite.com/conditions`) ou lien vers la page CGU de l'app. |
| **Localisation (arrière-plan)** | L'app affiche un **communiqué** avant la demande (chauffeur : « Position en arrière-plan »). Fournir la **vidéo YouTube** (max 30 s) montrant ce communiqué et la fonctionnalité (voir `docs/VIDEO_LOCALISATION_PLAY_STORE.md`). |
| **Classification du contenu** | Questionnaire à remplir |
| **Public cible** | Tranche d'âge (ex. 3+ ou 13+) |
| **Cible et contenu de l'app** | Public cible, publicité (oui/non), etc. |

### 4.4 Signature de l'application

- Utilisez **Play App Signing** (recommandé)
- Première publication : téléversez l'AAB, Google gère la clé de signature
- Si demandé : fournir la clé de téléversement (celle de votre keystore)

---

## 5. Préparer la fiche Play Store

### Captures d'écran (obligatoires)

- **Téléphone** : au moins 2 captures (min. 320 px, max. 3840 px)
- Formats conseillés : 1080 x 1920 px ou 1080 x 2340 px

### Texte de présentation

- **Titre** (30 caractères max) : `Dréba VTC`
- **Description courte** (80 caractères max)
- **Description longue** (4000 caractères max)

### Icône et bannière

- Icône : 512 x 512 px (PNG 32 bits)
- Bannière : 1024 x 500 px (optionnel)

---

## 6. Versions et build

- **version** dans `pubspec.yaml` : `1.0.0+1` (1.0.0 = versionName, 1 = versionCode)
- À chaque mise à jour : augmenter au moins le `versionCode` (partie après le `+`)

---

## 7. Checklist avant publication

- [ ] Keystore créé et sauvegardé
- [ ] `key.properties` configuré (hors Git)
- [ ] Build AAB réussi : `flutter build appbundle --release`
- [ ] Politique de confidentialité et conditions d'utilisation en ligne
- [ ] Fiche Play Store complète (texte, captures, icône)
- [ ] Classification du contenu validée
- [ ] Public cible et déclarations remplies
- [ ] `google-services.json` présent dans `android/app/`
- [ ] Firebase configuré (package `com.dreba.taxivtc`)

---

## 8. Publication

1. Play Console → Votre app → **Production** (ou **Tests internes** pour commencer)
2. **Créer une version**
3. Téléverser `app-release.aab`
4. Renseigner les notes de version
5. **Enregistrer** puis **Vérifier la version**
6. **Mettre en production** (ou soumettre pour examen)

---

## Liens utiles

| Ressource | URL |
|-----------|-----|
| Play Console | https://play.google.com/console |
| Politique de confidentialité | https://taxidrive.org/confidentialite.html |
| Conditions d'utilisation | https://taxidrive.org/conditions.html |
| Doc Flutter (déploiement) | https://docs.flutter.dev/deployment/android |
