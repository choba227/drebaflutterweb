# 🔥 Configuration Firebase - Guide Simple

## 🎯 Ce que vous devez faire

Vous devez configurer Firebase pour que votre application Flutter fonctionne sur Android et iOS.

## 📝 Étapes à suivre

### Étape 1 : Ouvrir PowerShell

1. Appuyez sur `Windows + X`
2. Cliquez sur "Windows PowerShell" ou "Terminal"
3. Naviguez vers votre projet :
   ```powershell
   cd "C:\Users\T460s\Documents\GitHub\testvtc\drebaflutter\Dreba Taxi VTC"
   ```

### Étape 2 : Installer l'outil de configuration

Copiez et collez cette commande dans PowerShell, puis appuyez sur Entrée :

```powershell
dart pub global activate flutterfire_cli
```

Attendez que ça se termine (vous verrez "Activated flutterfire_cli").

### Étape 3 : Ajouter l'outil au chemin

Copiez et collez cette commande :

```powershell
$env:PATH += ";$env:USERPROFILE\AppData\Local\Pub\Cache\bin"
```

### Étape 4 : Lancer la configuration

Copiez et collez cette commande :

```powershell
flutterfire configure
```

### Étape 5 : Suivre les instructions à l'écran

Quand vous lancez `flutterfire configure`, voici ce qui va se passer :

1. **Il va chercher vos projets Firebase** (quelques secondes)

2. **Il va vous demander de choisir un projet** :
   - Vous verrez une liste avec des flèches (↑↓)
   - Utilisez les flèches pour sélectionner **"testvtc-3ba2b"**
   - Appuyez sur **Entrée**

3. **Il va vous demander quelles plateformes configurer** :
   - Vous verrez une liste avec des cases à cocher
   - Utilisez **Espace** pour cocher :
     - ✅ **android** (obligatoire)
     - ✅ **ios** (si vous développez pour iPhone)
     - ✅ **web** (déjà configuré, vous pouvez le laisser)
   - Appuyez sur **Entrée** pour continuer

4. **Pour Android** :
   - Il va détecter automatiquement : `com.dreba.taxivtc`
   - Appuyez sur **Entrée** pour confirmer

5. **Pour iOS** (si vous l'avez coché) :
   - Il va détecter automatiquement : `com.dreba.vtc`
   - Appuyez sur **Entrée** pour confirmer

6. **C'est terminé !** 
   - Il va télécharger les fichiers nécessaires
   - Il va mettre à jour la configuration automatiquement

## ✅ Vérifier que ça a marché

Après avoir terminé, vérifiez que ces fichiers existent :

1. Ouvrez l'explorateur de fichiers
2. Allez dans : `C:\Users\T460s\Documents\GitHub\testvtc\drebaflutter\Dreba Taxi VTC\android\app\`
3. Vérifiez qu'il y a un fichier nommé **`google-services.json`**

Si ce fichier existe, c'est bon ! ✅

## 🆘 Si ça ne marche pas

### Problème : "dart n'est pas reconnu"
- Flutter n'est pas installé ou pas dans le PATH
- Installez Flutter depuis : https://flutter.dev/docs/get-started/install/windows

### Problème : "flutterfire n'est pas reconnu"
- Répétez l'étape 2 et 3

### Problème : "Project not found"
- Vous n'êtes pas connecté au bon compte Firebase
- Allez sur https://console.firebase.google.com/
- Vérifiez que vous voyez le projet "testvtc-3ba2b"

### Problème : La commande reste bloquée
- Appuyez sur `Ctrl + C` pour annuler
- Relancez `flutterfire configure`

## 📞 Besoin d'aide ?

Si vous êtes bloqué à une étape précise, dites-moi :
- À quelle étape vous êtes
- Quel message d'erreur vous voyez (copiez-le)
- Ce qui s'affiche à l'écran

---

**Résumé en 3 commandes :**

```powershell
cd "C:\Users\T460s\Documents\GitHub\testvtc\drebaflutter\Dreba Taxi VTC"
dart pub global activate flutterfire_cli
$env:PATH += ";$env:USERPROFILE\AppData\Local\Pub\Cache\bin"
flutterfire configure
```

Puis suivez les instructions à l'écran ! 🚀
