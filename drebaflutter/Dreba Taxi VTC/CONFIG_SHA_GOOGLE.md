# Configuration SHA et Google Sign-In pour Dréba VTC

## 1. Obtenir les empreintes SHA

### Keystore de debug (pour les tests)

Ouvrez PowerShell ou l'invite de commandes et exécutez :

```powershell
keytool -list -v -keystore "%USERPROFILE%\.android\debug.keystore" -alias androiddebugkey -storepass android -keypass android
```

### Keystore de release (pour l'APK de production)

Remplacez `C:\chemin\vers\votre-keystore.jks` et `votre-alias` par vos valeurs :

```powershell
keytool -list -v -keystore "C:\chemin\vers\votre-keystore.jks" -alias votre-alias
```

**Copiez** les valeurs `SHA1:` et `SHA-256:` affichées.

---

## 2. Ajouter les SHA dans Firebase

1. Allez sur [console.firebase.google.com](https://console.firebase.google.com)
2. Sélectionnez le projet **Dréba VTC**
3. ⚙️ **Paramètres du projet** → **Général**
4. Section **Vos applications** → app **Android**
5. **Empreintes de certificat SHA** → **Ajouter une empreinte**
6. Collez **SHA-1** puis **Enregistrer**
7. Répétez pour **SHA-256**

---

## 3. Télécharger google-services.json

1. Toujours dans la section Android → **Télécharger google-services.json**
2. Placez le fichier ici :
   ```
   android/app/google-services.json
   ```

---

## 4. Configurer Google Sign-In (OAuth)

1. Allez sur [console.cloud.google.com](https://console.cloud.google.com)
2. Sélectionnez le **même projet** que Firebase
3. **APIs & Services** → **Identifiants**
4. **Créer des identifiants** → **ID client OAuth 2.0**
5. Type : **Android**
6. Nom : `Dréba VTC Android`
7. **Nom du package** : `com.dreba.taxivtc` (ou celui de votre app)
8. **Empreinte du certificat SHA-1** : collez votre SHA-1
9. **Créer**

---

## 5. Vérifier

- **Package name** de l'app : `com.dreba.taxivtc`
- Assurez-vous que ce package est enregistré dans Firebase (Android)
- `google-services.json` doit être dans `android/app/`

---

## Résumé des liens

| Étape | URL |
|-------|-----|
| Firebase Console | https://console.firebase.google.com |
| Google Cloud Console | https://console.cloud.google.com |
