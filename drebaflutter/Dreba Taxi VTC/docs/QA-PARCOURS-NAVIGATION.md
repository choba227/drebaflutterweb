# QA — Parcours navigation & service Dreba VTC

Exécuter sur **web** (dreba.vercel.app) et **Android** avant mise en production.
Vider le cache navigateur après chaque déploiement web.

## A. Entrée & authentification

| # | Scénario | Étapes | Attendu |
|---|----------|--------|---------|
| A1 | Premier lancement | Ouvrir l'app | Splash → onboarding (1ère fois) ou welcome-choice |
| A2 | Choix profil | welcome-choice → Je suis client | Login client (push), retour → welcome-choice |
| A3 | Choix profil | welcome-choice → Je suis chauffeur | Login chauffeur, retour → welcome-choice |
| A4 | Connexion client | PIN valide | Dashboard client (pas welcome-choice) |
| A5 | Connexion chauffeur | PIN valide | Dashboard ou hello chauffeur |
| A6 | Déconnexion client | Dashboard → déconnexion | welcome-choice (pas splash bloqué) |
| A7 | Déconnexion chauffeur | Dashboard → déconnexion | welcome-choice |
| A8 | Déconnexion settings | Paramètres → déconnexion | welcome-choice |

## B. Client — réservation

| # | Scénario | Étapes | Attendu |
|---|----------|--------|---------|
| B1 | Nouvelle course | Dashboard → réserver → étapes 1-3 | Pas de redirect welcome |
| B2 | Publier | Confirmer et publier | Salle d'attente avec ID (pas brouillon) |
| B3 | Quitter pré-publication | Fermer avant publish | Dialog → dashboard |
| B4 | Quitter en attente | Fermer → annuler | Dashboard, pas snackbar Niamey |
| B5 | Course acceptée | Chauffeur accepte | Client redirigé course active / attente |
| B6 | Course terminée | Fin course | Retour dashboard, historique OK |
| B7 | Sans session | Ouvrir réservation sans login | push login, pas de boucle |

## C. Chauffeur — exploitation

| # | Scénario | Étapes | Attendu |
|---|----------|--------|---------|
| C1 | Mode en ligne web | Activer en ligne | Pas d'erreur locationAlways |
| C2 | Accepter course | Accepter demande | Course active, pas erreur Firebase opaque |
| C3 | Refuser course | Refuser | Reste dashboard, demande disparaît |
| C4 | Terminer course wallet | Clôture paiement wallet | Gains net + retirables cohérents |
| C5 | Finances | Voir solde opérationnel | Carte noire, libellé crédit courses |
| C6 | Recharge web | Photo + montant | Envoi OK (pas _Namespace) |
| C7 | Reçu flux | Détail opération → PDF | Toutes les lignes, PDF lisible |

## D. Portefeuille client

| # | Scénario | Étapes | Attendu |
|---|----------|--------|---------|
| D1 | Recharge Nita/Amana web | Photo + montant | Succès ou message clair |
| D2 | Flux transactions | Ouvrir détail → reçu | Infos complètes |
| D3 | Paiement course wallet | Course wallet terminée | Débit correct |

## E. Régressions navigation (critiques)

| # | Scénario | Attendu |
|---|----------|---------|
| E1 | Retour système pendant attente chauffeur | Dialog quitter, pas écran noir |
| E2 | URL `/client-login` directe | Page login, pas redirect welcome |
| E3 | URL `/driver-selection` sans ID (draft) | Publication OK |
| E4 | Session active + ouvrir `/welcome-choice` | Redirect dashboard ou course active |
| E5 | Après logout, bouton retour navigateur | Pas de retour au dashboard |

## F. Responsive (mobile web / Android)

- [ ] Pas de titre sous barre fixe
- [ ] Pas d'overflow horizontal 360px
- [ ] CTA réservation accessible clavier ouvert
- [ ] SafeArea status bar / nav bar Android 15

## Sign-off

| Rôle | Date | Web | Android | Notes |
|------|------|-----|---------|-------|
| | | ☐ | ☐ | |
