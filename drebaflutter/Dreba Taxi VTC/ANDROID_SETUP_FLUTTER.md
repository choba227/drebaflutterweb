# Configuration Android pour Flutter (Dreba Taxi VTC)

Votre `flutter doctor` signale deux points à corriger pour la chaîne Android.

---

## 1. Installer les Android SDK Command-line Tools

### Option A : Via Android Studio (recommandé)

1. Ouvrez **Android Studio**.
2. **File** → **Settings** (ou **Ctrl+Alt+S**).
3. **Appearance & Behavior** → **System Settings** → **Android SDK**.
4. Onglet **SDK Tools**.
5. Cochez **Android SDK Command-line Tools (latest)**.
6. Cliquez **Apply** puis **OK** et attendez l’installation.

### Option B : Vous avez déjà téléchargé (Documents)

Vous avez **cmdline-tools** dans `C:\Users\T460s\Documents\cmdline-tools` :

1. Créez le dossier :  
   `C:\Users\T460s\AppData\Local\Android\Sdk\cmdline-tools\latest`
2. Copiez **tout le contenu** de `C:\Users\T460s\Documents\cmdline-tools` (dossiers `bin`, `lib` et fichiers) dans ce dossier **latest**.
3. Résultat attendu :  
   `C:\Users\T460s\AppData\Local\Android\Sdk\cmdline-tools\latest\bin\sdkmanager.bat`

**Ou** double-cliquez sur **`install_cmdline_to_sdk.bat`** (dans le projet Flutter) pour faire la copie automatiquement.

### Option C : Téléchargement manuel (zip)

1. Allez sur : https://developer.android.com/studio#command-line-tools-only  
2. Téléchargez **Windows** : `commandlinetools-win-13114758_latest.zip`.
3. Décompressez : vous obtenez **cmdline-tools** avec un sous-dossier **latest**.
4. Copiez le dossier **cmdline-tools** dans :  
   `C:\Users\T460s\AppData\Local\Android\Sdk\`

---

## 2. Définir ANDROID_HOME (si ce n’est pas déjà fait)

Sous Windows, en **variable d’environnement utilisateur** :

- **Nom :** `ANDROID_HOME`  
- **Valeur :** `C:\Users\T460s\AppData\Local\Android\Sdk`

Pour modifier :

1. **Paramètres** → **Système** → **À propos** → **Paramètres système avancés**  
   ou rechercher « variables d’environnement ».
2. **Variables d’environnement**.
3. Sous **Variables utilisateur**, **Nouvelle** :  
   - Nom : `ANDROID_HOME`  
   - Valeur : `C:\Users\T460s\AppData\Local\Android\Sdk`
4. Dans **Path**, ajoutez (si pas déjà présents) :  
   - `%ANDROID_HOME%\platform-tools`  
   - `%ANDROID_HOME%\cmdline-tools\latest\bin`
5. Validez par **OK** partout, puis **fermez et rouvrez** le terminal (ou Cursor).

---

## 3. Accepter les licences Android

Une fois les command-line tools installés et ANDROID_HOME défini :

```powershell
flutter doctor --android-licenses
```

Répondez **y** (ou **yes**) à chaque licence proposée.

---

## 4. Vérifier

```powershell
flutter doctor -v
```

La section **Android toolchain** ne doit plus afficher de croix rouges pour cmdline-tools ni pour les licences.

---

## Références

- [Flutter – Android setup (Windows)](https://docs.flutter.dev/get-started/install/windows#android-setup)
- [Android Studio – Command-line tools only](https://developer.android.com/studio#command-line-tools-only)
