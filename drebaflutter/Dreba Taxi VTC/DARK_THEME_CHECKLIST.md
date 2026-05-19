# Liste de vérification – Dark theme (Dreba Taxi VTC)

Vérification de la cohérence visuelle et du contraste en mode sombre sur les écrans principaux.

---

## Accueil & authentification

| Écran | Vérifié | Notes |
|-------|---------|------|
| **Welcome / Choix client ou chauffeur** | ✅ | Fond sombre, cases lisibles, boutons cohérents |
| **Écran de connexion / inscription** | ✅ | client/driver/email login & register, client_register, forgot_pin : scaffold, champs, boutons, textes adaptés au dark |

---

## Client

| Écran | Vérifié | Notes |
|-------|---------|------|
| **Dashboard client** | ✅ | Cohérence des cartes et barre du bas |
| **Formulaire de réservation (accueil)** | ✅ | Carte, panneau départ/destination, suggestions, étape 2 (type chauffeur, passager, paiement, récap, bouton confirmer) |
| **Étape 2 réservation – cases passager** | ✅ | Champs Nom/Téléphone du passager : fillColor, bordures, labels, hints |
| **Publication de la demande (matching)** | ✅ | Scaffold, AppBar, états (préparation, publication, recherche), barre de progression, carte meilleur match, résumé course, erreur |
| **Recharge** | ✅ | Formulaire, montants, reçu |
| **Favoris** | ✅ | Liste, cartes, couleurs |
| **Contact** | ✅ | Formulaire, champs, boutons |
| **Objets perdus** | ✅ | Liste et détails |
| **Services** (sans barre du bas) | ✅ | Contenu et navigation |

---

## Chauffeur

| Écran | Vérifié | Notes |
|-------|---------|------|
| **Dashboard chauffeur** | ✅ | Cartes, statut, boutons |
| **Case « Demandes à l’alentour »** (accueil) | ✅ | Style dark aligné |
| **Flux (transactions)** | ✅ | Lignes, déductions en rouge, détail |
| **Détail transaction + reçu** | ✅ | Bottom sheet et dialogue reçu |
| **Pénalités** | ✅ | Liste, modal contestation |
| **Portefeuille (détails)** | ✅ | Cartes, sections, historique, retraits, commissions, encaissements, modals |
| **Recharger mon compte (chauffeur)** | ✅ | Header, solde, instructions, montants, options WhatsApp/code/reçu, statut reçus |
| **Course active** | ✅ | Annulation, infos course |

---

## Composants sensibles (à contrôler en dark)

- **App bars** : fond, titre, icônes
- **Cartes** : surface, bordure, ombre
- **Formulaires** : champs, labels, placeholders, erreurs
- **Boutons** : primaire, secondaire, texte
- **Listes** : séparateurs, lignes cliquables, couleurs de montant (vert / rouge)
- **Modals / bottom sheets** : fond, texte, boutons
- **Reçus (PDF / image)** : logo DREBA, lisibilité (thème appliqué au widget)

---

## Récapitulatif

- **Accueil & auth** : welcome_choice ✅
- **Client** : dashboard, formulaire réservation, recharge, favoris, contact, objets perdus, services ✅
- **Chauffeur** : dashboard, flux, pénalités, portefeuille, course active ✅

En cas de nouvel écran ou refonte, repasser cette checklist et cocher les éléments vérifiés en mode sombre.
