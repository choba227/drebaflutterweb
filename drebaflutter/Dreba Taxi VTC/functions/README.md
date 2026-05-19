# Cloud Functions Dréba VTC

## Fonctionnalités

- **notifyDriversOnNewBooking** : Déclenchée à la création d'une réservation. Trouve les chauffeurs en ligne à proximité (rayon 15 km) et leur envoie une notification push FCM. Enregistre la notification dans Firestore pour l'historique de la cloche.

- **notifyClientOnBookingUpdate** : Déclenchée à la mise à jour d'une réservation. Notifie le client quand le statut change :
  - **accepted** : "Chauffeur trouvé - [nom] a accepté votre course"
  - **in_progress** : "Course en cours"
  - **completed** : "Course terminée"
  - **cancelled** : "Course annulée"
  - **rejected** : "Recherche en cours - Aucun chauffeur disponible"

## Déploiement

1. Installer les dépendances :
   ```bash
   cd functions
   npm install
   ```

2. Déployer sur Firebase :
   ```bash
   firebase deploy --only functions
   ```

3. Vérifier les logs :
   ```bash
   firebase functions:log
   ```

## Prérequis

- Node.js 18+
- Projet Firebase configuré (`firebase use`)
- Compte de service avec les permissions Firestore et FCM
