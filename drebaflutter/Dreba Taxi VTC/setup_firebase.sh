#!/bin/bash

echo "========================================"
echo "Configuration Firebase pour Dréba VTC"
echo "========================================"
echo ""

echo "[1/4] Vérification de Flutter..."
if ! command -v flutter &> /dev/null; then
    echo "ERREUR: Flutter n'est pas installé ou n'est pas dans le PATH"
    exit 1
fi
flutter --version
echo ""

echo "[2/4] Installation de FlutterFire CLI..."
dart pub global activate flutterfire_cli
if [ $? -ne 0 ]; then
    echo "ERREUR: Impossible d'installer FlutterFire CLI"
    exit 1
fi
echo ""

echo "[3/4] Nettoyage du projet..."
flutter clean
flutter pub get
echo ""

echo "[4/4] Configuration Firebase..."
echo ""
echo "IMPORTANT: Cette commande va vous demander de:"
echo "- Vous connecter à votre compte Firebase"
echo "- Sélectionner votre projet (testvtc-3ba2b)"
echo "- Configurer les applications Android et iOS"
echo ""
read -p "Appuyez sur Entrée pour continuer..."

flutterfire configure

if [ $? -ne 0 ]; then
    echo ""
    echo "ERREUR: La configuration Firebase a échoué"
    echo "Consultez FIREBASE_SETUP.md pour la configuration manuelle"
    exit 1
fi

echo ""
echo "========================================"
echo "Configuration Firebase terminée avec succès!"
echo "========================================"
echo ""
echo "Prochaines étapes:"
echo "1. Vérifiez que google-services.json est dans android/app/"
echo "2. Vérifiez que GoogleService-Info.plist est dans ios/Runner/"
echo "3. Testez l'application: flutter run"
echo ""
