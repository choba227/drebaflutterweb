# 🔧 Fix: Erreur ic_launcher manquant

## Problème
L'erreur `resource mipmap/ic_launcher not found` se produit car les icônes de lancement Android n'ont pas été créées.

## Solution rapide

### Option 1 : Script PowerShell (Recommandé)
1. Ouvrez PowerShell dans le dossier du projet Flutter
2. Exécutez :
```powershell
powershell -ExecutionPolicy Bypass -File fix_icons.ps1
```

### Option 2 : Script Batch
1. Double-cliquez sur `setup_icons.bat`
2. Ou exécutez dans CMD :
```cmd
setup_icons.bat
```

### Option 3 : Manuellement
1. Créez ces dossiers dans `android\app\src\main\res\` :
   - `mipmap-mdpi`
   - `mipmap-hdpi`
   - `mipmap-xhdpi`
   - `mipmap-xxhdpi`
   - `mipmap-xxxhdpi`

2. Copiez `Icon\Logo.png` dans chaque dossier sous le nom `ic_launcher.png`

### Option 4 : Utiliser flutter_launcher_icons
```bash
flutter pub get
dart run flutter_launcher_icons
```

## Vérification
Après avoir créé les icônes, vérifiez que les fichiers existent :
```
android\app\src\main\res\mipmap-mdpi\ic_launcher.png
android\app\src\main\res\mipmap-hdpi\ic_launcher.png
android\app\src\main\res\mipmap-xhdpi\ic_launcher.png
android\app\src\main\res\mipmap-xxhdpi\ic_launcher.png
android\app\src\main\res\mipmap-xxxhdpi\ic_launcher.png
```

## Build
Une fois les icônes créées, vous pouvez builder :
```bash
flutter build apk
```
