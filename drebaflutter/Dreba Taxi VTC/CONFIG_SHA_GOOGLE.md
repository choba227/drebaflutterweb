# Configuration SHA et Google Sign-In pour Dréba VTC

## Clé Play actuelle (upload)

- **Alias** : `dreba`
- **SHA-1** : `6B:F5:B7:03:3D:E5:DF:C1:BF:75:DD:E9:7D:1E:BC:0F:71:8C:04:01`
- Cette empreinte est déjà dans `android/app/google-services.json` (`certificate_hash` `6bf5b703…`).
- Ajoutez aussi le **SHA-256** du même keystore dans Firebase (Paramètres du projet → app Android `com.dreba.taxivtc`) pour Play Integrity / OTP.

## 1. Obtenir les empreintes SHA

### Keystore de debug (pour les tests)

Ouvrez PowerShell ou l'invite de commandes et exécutez :

```powershell
keytool -list -v -keystore "%USERPROFILE%\.android\debug.keystore" -alias androiddebugkey -storepass android -keypass android
```

### Keystore de release (Play)

```powershell
keytool -list -v -keystore "/opt/cursor/artifacts/play-store-release/upload-keystore.jks" -alias dreba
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
