@echo off
echo ========================================
echo Configuration Firebase pour Dréba VTC
echo ========================================
echo.

echo [1/4] Verification de Flutter...
flutter --version
if %errorlevel% neq 0 (
    echo ERREUR: Flutter n'est pas installe ou n'est pas dans le PATH
    pause
    exit /b 1
)
echo.

echo [2/4] Installation de FlutterFire CLI...
dart pub global activate flutterfire_cli
if %errorlevel% neq 0 (
    echo ERREUR: Impossible d'installer FlutterFire CLI
    pause
    exit /b 1
)
echo.

echo [3/4] Nettoyage du projet...
flutter clean
flutter pub get
echo.

echo [4/4] Configuration Firebase...
echo.
echo IMPORTANT: Cette commande va vous demander de:
echo - Vous connecter a votre compte Firebase
echo - Selectionner votre projet (testvtc-3ba2b)
echo - Configurer les applications Android et iOS
echo.
pause

flutterfire configure

if %errorlevel% neq 0 (
    echo.
    echo ERREUR: La configuration Firebase a echoue
    echo Consultez FIREBASE_SETUP.md pour la configuration manuelle
    pause
    exit /b 1
)

echo.
echo ========================================
echo Configuration Firebase terminee avec succes!
echo ========================================
echo.
echo Prochaines etapes:
echo 1. Verifiez que google-services.json est dans android/app/
echo 2. Verifiez que GoogleService-Info.plist est dans ios/Runner/
echo 3. Testez l'application: flutter run
echo.
pause
