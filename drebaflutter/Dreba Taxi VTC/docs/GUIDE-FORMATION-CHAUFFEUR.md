# Guide de formation — App chauffeur Dréba Taxi VTC

> **Pour qui ?** Toute personne qui veut conduire avec Dréba, même sans expérience d’applications de VTC.  
> **Objectif :** à la fin de ce guide, tu sais te connecter, te mettre en ligne, accepter une course, la terminer, gérer ton argent, et éviter les erreurs qui bloquent le compte.  
> **Règle d’or :** les boutons cités ici sont ceux **réels** de l’application. Si un libellé change un jour dans l’app, suis toujours ce que tu vois à l’écran.

---

## Comment lire ce guide (méthode)

1. Lis d’abord le **vocabulaire** (5 minutes).
2. Suis les chapitres **dans l’ordre** : inscription → argent → en ligne → course → après la course.
3. À chaque chapitre, fais le **mini-exercice** si tu as l’app sous la main.
4. Garde le **mémo final** près de toi les premiers jours.

Pédagogie simple : on explique **quoi** (l’écran), **pourquoi** (à quoi ça sert), **comment** (les gestes), puis **attention** (les pièges).

---

## 1. Vocabulaire — les mots de l’app

| Mot dans l’app | En français simple |
|---|---|
| **Disponible** | Tu es en ligne : l’app peut t’envoyer des demandes. |
| **Indisponible / Hors ligne** | Tu ne reçois pas de courses. |
| **Prise en charge (pickup)** | L’endroit où le client monte. |
| **Destination** | L’endroit où le client descend. |
| **Solde opérationnel** | L’argent « crédit » qui te permet d’accepter des courses (commission prélevée dessus). |
| **Argent retirables (Portefeuille)** | Tes gains déjà confirmés que tu peux demander à retirer. |
| **Commission Dréba** | La part de Dréba sur le prix de la course (environ **20 %** par défaut). |
| **Revenu net** | Ce que tu gagnes après commission (environ **80 %** du prix course). |
| **Fiabilité client** | Une note pour t’aider à juger le client avant d’accepter. |
| **Overlay / feuille / dialog** | Une fenêtre qui s’ouvre **par-dessus** l’écran (pas une nouvelle page complète). |
| **Sheet (bottom sheet)** | Panneau qui monte du bas de l’écran. |

### Image mentale de ton argent (très important)

Imagine **deux tiroirs** :

```
┌─────────────────────────────┐     ┌─────────────────────────────┐
│  Tiroir A                   │     │  Tiroir B                   │
│  SOLDE OPÉRATIONNEL         │     │  ARGENT RETIRABLES          │
│                             │     │                             │
│  Sert à : accepter          │     │  Sert à : retirer chez toi  │
│  des courses                │     │  (NITA / AMANA / WhatsApp)│
│                             │     │                             │
│  Minimum pour travailler :  │     │  Minimum pour retirer :     │
│  ~ 2 000 FCFA               │     │  1 000 FCFA                 │
└─────────────────────────────┘     └─────────────────────────────┘
```

- Quand tu **acceptes** une course, Dréba prélève la commission sur le **tiroir A**.
- Quand un paiement digital est confirmé, ton gain peut alimenter le **tiroir B**.
- Ne confonds jamais les deux : avoir beaucoup dans B ne suffit pas toujours pour accepter si A est trop bas.

---

## 2. Première arrivée : devenir chauffeur

### 2.1 Choisir ton profil

1. Ouvre l’app Dréba.
2. Sur l’écran **Choisissez votre profil**, appuie sur **Je suis chauffeur**.
3. Tu arrives sur l’**Espace Chauffeur VTC**.

### 2.2 Déjà un compte ? → Connexion

Sur l’écran de connexion, tu peux utiliser notamment :

- **Continuer** / **Se connecter** (téléphone + mot de passe selon le flux)
- **Code par SMS**
- **Continuer avec Google** / **Continuer avec Apple** (si disponible sur ton appareil)
- **Connexion par Empreinte** (si tu l’as activée)
- Lien **Mot de passe oublié ?**
- Bouton **Devenir chauffeur** si tu n’as pas encore de compte

Si le numéro n’existe pas côté chauffeur, l’app peut afficher **Compte chauffeur introuvable** → choisis **Devenir chauffeur** ou **Annuler**.

### 2.3 Pas encore de compte ? → Inscription (5 étapes)

L’inscription est un parcours guidé. Prépare :

- ton téléphone Niger,
- une photo de toi,
- une photo de ta CNI,
- ton permis nigérien (numéro + scan),
- les infos véhicule (plaque, type, marque/modèle, photo).

| Étape | Titre à l’écran | Ce que tu remplis |
|---|---|---|
| 1 | **Informations personnelles** | Prénom *, Nom *, email (optionnel), **Numéro de téléphone Niger ***, photo chauffeur, photo CNI |
| 2 | **Permis de conduire** | **Numéro de permis nigérien ***, scan du permis |
| 3 | **Informations véhicule** | Plaque (ex. format `43A 36A.82`), type **Taxi Simple / Standard / VIP**, marque/modèle *, photo véhicule |
| 4 | **Sécurité du compte** | Mot de passe + confirmation |
| 5 | **Conditions d'utilisation** | Case à cocher : tu acceptes les conditions **et** le suivi de localisation en temps réel |

Boutons utiles : **Précédent**, **Suivant**, **Galerie**, **Caméra**, puis **Continuer — vérifier mon numéro**.

### 2.4 Vérification SMS (OTP)

- Écran : **Étape finale — Vérification SMS**
- Entre le code reçu.
- Tu peux **Renvoyer le code** si besoin.
- Succès : **Inscription réussie !**  
  Message important : ta demande est **en attente d’approbation**.

### 2.5 Les 3 statuts de ton compte

| Statut | Signification | Que faire |
|---|---|---|
| **pending** (en attente) | Dossier reçu, pas encore validé | Attendre la validation admin. Tu ne peux pas vraiment travailler. |
| **approved** (approuvé) | Tu peux démarrer | Suivre l’onboarding, recharger, passer **Disponible**. |
| **rejected** (refusé) | Dossier non accepté | Contacter Dréba pour comprendre / corriger. |

**À retenir :** « Inscription réussie » ≠ « Je peux déjà prendre des clients ». Il faut l’**approbation**.

---

## 3. Après approbation : l’onboarding (écrans par-dessus)

Quand ton compte passe en **approved**, l’app peut afficher un parcours plein écran (overlay) :

1. **Bienvenue sur Dréba VTC**
2. **Portefeuille crédit** — explique la commission (15 % Simple/Standard, 20 % VIP) prélevée à l’acceptation
3. **Commission transparente** — le client paie le prix affiché ; tu reçois ~80 %
4. **Votre 1ère course** — les 5 gestes essentiels

Boutons : **Suivant**, puis **Commencer à conduire** (ou **Passer**).

Termine ce parcours pour travailler tranquillement sur le tableau de bord.

---

## 4. La formation courte dans l’app

Dans **Prise de course** (menu profil), tu as un lien **Formation chauffeur**.

Trois modules :

1. **Annulations** — n’annule qu’en force majeure ; **plus de 5 annulations** peut bloquer le compte.
2. **GPS & navigation** — GPS activé en ligne et pendant la course ; mets à jour les étapes correctement.
3. **Politesse & service** — salue, conduis prudemment, ne demande pas de paiement hors Dréba.

Boutons : **Suivant**, puis **Terminer la formation**.

---

## 5. Le tableau de bord : ta « maison »

Après connexion, tu es sur le **dashboard chauffeur** avec **4 onglets** en bas :

| Onglet | À quoi ça sert |
|---|---|
| **Accueil** | Revenu net, interrupteur Disponible/Indisponible, argent retirables, aperçu des demandes |
| **Courses** | Liste des demandes dans ton rayon (quand tu es en ligne) |
| **Activité** | Historique des courses (terminées / annulées) et détails de gains |
| **Finances** | Solde opérationnel, recharges, transactions, retraits |

En haut : ton nom (ou **Taxi DREBA**), la **cloche** des notifications, et ton **avatar** (tooltip **Mon profil**).

### Menu avatar (sheet du bas)

- **Mon compte** → modifier le profil  
- **Finances** → solde, transactions, retraits  
- **Prise de course** → rayon, sons, vibration  
- **Paramètres généraux**  
- **Déconnexion** (confirmation : **Voulez-vous vraiment vous déconnecter ?**)

---

## 6. Accueil — ce que tu vois en premier

### 6.1 Carte **Revenu net**

- Titre du type **Revenu net · Aujourd'hui** (filtre période).
- Sous-titre : **Après commission Dréba**.
- Menu période (petit bouton calendrier) : **Total**, **Aujourd'hui**, **Cette semaine**, **Ce mois**.

Ça te montre tes gains nets filtrés — pas le solde de retrait.

### 6.2 Interrupteur **Disponible** / **Indisponible**

- **Disponible** + texte **Prêt à recevoir des courses** → tu peux recevoir des demandes.
- **Indisponible** + **Hors ligne** → silence radio.

### 6.3 Carte **Argent retirables (Portefeuille)**

- Montant que tu peux demander à retirer.
- Bouton **Retirer** / **Retrait**.
- Messages possibles :
  - **À retirer — paiements digitaux confirmés**
  - **Minimum 1 000 FCFA pour retirer**

### 6.4 **Demandes à l'alentour**

Aperçu rapide des courses proches, avec actions comme **Voir tout**, **Prendre la course**, **Refuser**, **Voir le trajet sur la carte**.

---

## 7. Avant de travailler : recharger et comprendre les seuils

### 7.1 Seuils à connaître (valeurs par défaut de l’app)

| Règle | Valeur typique | Effet |
|---|---|---|
| Solde min pour opérer | **2 000 FCFA** | Sinon : **Crédit insuffisant** — pas de demandes |
| Dette bloquante | **−2 000 FCFA** | Dialog **Services suspendus** |
| Commission à l’acceptation | **15 %** Simple/Standard, **20 %** VIP | Prélevée surtout sur le solde opérationnel |
| Retrait minimum | **1 000 FCFA** | Bouton retrait inutilisable en dessous |
| Rayon de réception | **2 à 25 km** (défaut **10 km**) | Filtre des demandes autour de toi |

> Ces montants peuvent être ajustés côté configuration serveur ; l’esprit reste le même.

### 7.2 Page **Recharger mon compte**

Chemin typique : Finances → **Recharger**, ou depuis un dialog **Crédit insuffisant**.

Trois voies :

1. **1. Reçu NITA/AMANA** — photo/PDF du reçu → **Envoyer**
2. **2. Code Dréba** — format du type `DREBA-XXXX-XXXX-XXXX` → **Recharger**
3. **3. WhatsApp** → **Ouvrir WhatsApp**

Montants préréglés courants : **1 000, 2 000, 3 000, 5 000, 10 000, 20 000** FCFA.

### 7.3 Messages solde (lis-les, ils te guident)

- **Solde insuffisant — rechargez pour accepter des courses**
- **Solde bas — pensez à recharger bientôt**
- **Cet Argent vous permet d'accepter des courses**

### Mini-exercice

Avant de passer **Disponible**, vérifie dans **Finances** que ton **Solde opérationnel** est au moins à **2 000 FCFA**.

---

## 8. Passer en **Disponible** (en ligne)

Ordre réel dans l’app :

1. Solde opérationnel suffisant (et pas de suspension pour dette).
2. Tu actives **Disponible**.
3. Dialog **Position en arrière-plan** → choisis **Autoriser** (recommandé) ou **Plus tard**.
4. Le GPS doit pouvoir suivre ta position.
5. L’app te place prêt à recevoir des courses.

**Pourquoi le GPS arrière-plan ?**  
Sans position fiable, Dréba ne peut pas te proposer des courses proches ni guider le client. C’est une condition de travail, pas une option « esthétique ».

Si le solde est trop bas : dialog **Crédit insuffisant** avec **OK** / **Recharger**.  
Si services suspendus : dialog **Services suspendus**.

---

## 9. Recevoir et accepter une course

### 9.1 Où apparaissent les demandes ?

- Aperçu sur **Accueil** (**Demandes à l'alentour**)
- Liste complète dans l’onglet **Courses**

Si tu es offline, **Courses** peut afficher **Indisponible** avec un message du type : *Passez en Disponible dans l'onglet Accueil…*

### 9.2 Ce qu’une carte de demande montre

- Adresse / trajet
- Distance
- Type de service : **Simple / Standard / VIP**
- Mode de paiement : **Espèces / Wallet / NITA / AMANA**
- Badge **Fiabilité client** (étoiles)
- Commission estimée
- Boutons **Accepter** / **Refuser** (ou **Prendre la course**)

### 9.3 Aperçu carte (sheet)

**Voir le trajet sur la carte** ouvre **Aperçu du trajet** :

- ta position,
- **Prise en charge**,
- **Destination**,
- commission,
- **Fiabilité client**,
- boutons **Accepter la course** / **Refuser**.

### 9.4 Avant que l’acceptation soit validée

L’app peut afficher des overlays de sécurité :

| Situation | Fenêtre | Que faire |
|---|---|---|
| Pas assez sur le solde ops pour la commission | **Fonds insuffisants pour accepter** | **Recharger** ou **Annuler** |
| La commission doit prendre sur les gains retirables | **Confirmer l'utilisation des gains** | **Continuer**, **Recharger**, ou **Annuler** |

Si tout va bien → tu ouvres la page **course active**.

### 9.5 Sons et vibration

Dans **Prise de course** :

- **Rayon de réception des demandes**
- **Sons de notification**
- **Vibration**
- **Navigation automatique** (préférence enregistrée)
- **Réinitialiser aux valeurs par défaut**
- Lien **Formation chauffeur**

---

## 10. La course active — le cœur du métier

C’est l’écran carte + panneaux. Les panneaux **Infos** et **Actions** peuvent se **masquer tout seuls** après environ **30 secondes** pour laisser la carte lisible. Tu peux les rouvrir avec **Infos** / les boutons d’action, ou **Masquer** manuellement.

### 10.1 Les phases (dans l’ordre)

Pense à une **timeline** :

```
Accepté → Pickup → Course → Paiement → Terminé
```

| Phase (idée) | Bandeau typique | Ton action principale |
|---|---|---|
| Tu vas chercher le client | **Récupérer le client** | Approche + **GPS** + **Je suis arrivé** |
| Tu attends le client | **En attente du client** | **Démarrer la course** |
| Client à bord | **Direction destination** / **Départ enregistré** | Conduis + **GPS** + **Arrivé à destination** |
| Arrivé | **Course terminée** (bandeau de fin de trajet) | **Terminer la course** / éventuellement **Signaler un problème** |

### 10.2 Distances GPS (très concret)

| Bouton | Condition GPS dans l’app |
|---|---|
| **Je suis arrivé** | Activé quand tu es à **≤ 500 m** du point de prise en charge. Sinon le bouton peut afficher **Approchez…** |
| **Arrivé à destination** | Activé quand tu es à **≤ 50 m** de la destination |

Astuce pédagogique :  
- Au pickup, l’app est **plus tolérante** (500 m) pour les imprécisions GPS en ville.  
- À la destination, elle est **plus stricte** (50 m) pour valider la fin de trajet.

### 10.3 Checklist « une course parfaite »

1. Accepter la course.  
2. Appuyer sur **GPS** si besoin → sheet **Autre application** → **Google Maps** ou **Waze**.  
3. Rouler vers le client.  
4. Quand tu es assez proche → **Je suis arrivé** (un message chat auto peut partir : *« Je suis arrivé au point de prise en charge. »*).  
5. Le client monte → **Démarrer la course**.  
6. Rouler vers la destination.  
7. À proximité → **Arrivé à destination**.  
8. Finaliser avec **Terminer la course** (écran peut afficher **Finalisation…**).  
9. Gérer le paiement selon le mode (espèces, NITA, AMANA, wallet).  
10. Si souci de paiement / comportement → **Signaler un problème**.

### 10.4 Chat pendant la course

- Bouton / FAB **Msg**
- Titre : **Messagerie course**
- Messages rapides possibles : **Je suis devant**, **Je suis en route**, **Petit retard, j'arrive bientôt**, **Pouvez-vous descendre ?**

Utilise le chat plutôt que d’appeler hors app quand c’est possible : ça laisse une trace utile en cas de litige.

### 10.5 SOS

Bouton **SOS** → dialog **SOS — Urgence** → **Envoyer SOS**.  
En parallèle, en cas de danger réel, appelle aussi les secours locaux (l’app peut rappeler d’appeler le **17**).

### 10.6 Annuler une course (à éviter)

Dialog **Annuler la réservation** avec raisons du type :

- **Changement de plan**
- **Trop long d'attente**
- **Prix trop élevé**
- **Erreur de réservation**
- **Autre**

Boutons : **Ne pas annuler**, **Confirmer l'annulation**.

#### Règles métier à retenir

- **Plus de 5 annulations** après acceptation (ou trop de signalements clients) → overlay **Compte suspendu** avec **Appeler Dréba** / **Demander le déblocage (WhatsApp)**.
- Annulation **peu après** l’acceptation : la commission peut être remboursée.
- Annulation **trop tard** : Dréba peut en conserver une partie (politique commission).

**Conseil lycée :** annuler = casser un rendez-vous. Fais-le seulement si tu ne peux vraiment pas honorer la course, et préviens via le chat.

### 10.7 Signaler un problème (litige)

Sheet **Signaler un problème**, motifs possibles :

- **Le client n'a pas payé**
- **Paiement partiel / montant incorrect**
- **Comportement inapproprié**
- **Sécurité / danger**
- **Adresse / destination incorrecte**
- **Client introuvable au pickup**
- **Suspicion de fraude**
- **Autre réclamation**

Champ **Précisions (optionnel)** → **Envoyer à l'admin**.

---

## 11. Onglet **Activité** — ton historique

Tu y vois notamment :

- compteurs **Total**, **Terminées**, **Annulées**
- courses **Terminée** / **Annulée**
- filtre de période (même logique que le revenu net : Total / Aujourd'hui / semaine / mois)

En ouvrant une course, tu peux voir :

- **Votre gain net**
- **Montant course (client)**
- **Commission Dréba**
- sections **Itinéraire**, **Détails**, éventuellement **Annulation**
- le mode de paiement (Espèces, AMANA, NITA, Wallet…)

---

## 12. Onglet **Finances** — le compte en banque de ton activité

Deux segments :

1. **Vue d'ensemble**
2. **Transactions**

### Vue d’ensemble

- **Argent retirables (Portefeuille)** + **Retirer**
- **Solde opérationnel** + **Recharger**
- Lien **Voir toutes les transactions**
- Section **Encaissements par course**

### Transactions

Filtres utiles : **Tous**, **Commissions**, **Remboursements commissions**, **Recharges**, **Retraits**, **Gains course**, **Débits course**, **Pénalités**.

Types fréquents : **Commission**, **Recharge**, **Gain course**, **Retrait**, **Pénalité**, etc.  
Statuts : **Terminé**, **En attente**, **Échoué**.

### Retrait — dialog **Retirer mes gains**

1. Montant ≥ **1 000 FCFA** (raccourcis souvent 2 000 / 5 000 / 10 000 / 20 000).
2. Mode : **NITA**, **AMANA**, ou **WhatsApp**.
3. **Demander le retrait** → attente de traitement / approbation.

---

## 13. Profil et documents

**Modifier mon profil** (via **Mon compte**) :

- Prénom, Nom, Email, Téléphone (8 chiffres)
- Type de service (**Taxi Simple / Standard / VIP**)
- Permis, plaque, marque, couleur, photo véhicule
- QR **NITA** / **AMANA** (optionnels, utiles pour les paiements mobiles)
- Mot de passe si demandé
- Bouton **Enregistrer**

Garde des photos nettes : elles servent à la confiance client et aux contrôles.

---

## 14. Design de l’app : comment « lire » l’écran sans te perdre

L’app chauffeur suit une logique visuelle volontairement simple :

1. **Une action principale à la fois** pendant la course (ex. *Je suis arrivé*, puis *Démarrer*, puis *Arrivé à destination*).
2. **Overlays / sheets** pour les décisions importantes (accepter, retirer, litige, SOS) — tu confirmes avant que ça s’applique.
3. **Carte en fond** pendant la course ; les infos se replient pour ne pas cacher la route.
4. **Couleurs métier** (or / orange Dréba) pour les cartes d’argent et les actions clés.
5. **Badges** (fiabilité client, mode de paiement) = infos secondaires, pas le bouton principal.

Si un panneau disparaît : ce n’est souvent **pas un bug**, c’est l’auto-masquage pour garder la carte lisible. Rouvre avec **Infos**.

---

## 15. Scénario complet (histoire)

**Aïcha, 18 ans, vient d’être approuvée.**

1. Elle termine l’onboarding → **Commencer à conduire**.  
2. Elle va dans **Finances** → **Recharger** → envoie un reçu NITA de 5 000 FCFA.  
3. Quand le solde opérationnel est OK, elle va sur **Accueil** → **Disponible** → **Autoriser** la position.  
4. Une demande apparaît → elle ouvre **Voir le trajet sur la carte** → **Accepter la course**.  
5. Elle suit le GPS, approche, appuie sur **Je suis arrivé**, puis **Démarrer la course**.  
6. À destination (près du point) → **Arrivé à destination** → **Terminer la course**.  
7. Le client paie (espèces ou mobile).  
8. Le soir, elle regarde **Activité** et **Revenu net · Aujourd'hui**, puis demande un **Retrait** si elle a ≥ 1 000 FCFA retirables.

Si tu peux refaire ce scénario sans regarder le guide, tu maîtrises l’essentiel.

---

## 16. Erreurs fréquentes (et comment les éviter)

| Erreur | Conséquence | Bon réflexe |
|---|---|---|
| Passer Disponible sans recharger | **Crédit insuffisant** | Recharger d’abord (≥ ~2 000 FCFA ops) |
| Confondre solde ops et argent retirables | « J’ai de l’argent mais je ne peux pas accepter » | Regarder **Solde opérationnel** |
| Appuyer sur **Je suis arrivé** trop tôt | Bouton **Approchez…** / action refusée | Approcher à ≤ 500 m |
| Oublier **Démarrer la course** | Le client croit que tu n’as pas démarré | Toujours démarrer quand le client est à bord |
| Annuler souvent | **Compte suspendu** après trop d’annulations | Annuler seulement en force majeure + chat |
| Refuser le GPS arrière-plan | Mauvaise réception / suivi | **Autoriser** pour travailler correctement |
| Demander un paiement hors app | Contre les règles + litiges | Utiliser les flux Dréba (espèces / NITA / AMANA / wallet) |

---

## 17. Mémo poche (à photographier)

```
1. Compte approuvé ?
2. Solde opérationnel ≥ ~2 000 FCFA ?
3. Accueil → Disponible → Autoriser GPS
4. Courses → Accepter (vérifier fiabilité + paiement)
5. Je suis arrivé (≤ 500 m) → Démarrer → Arrivé à destination (≤ 50 m) → Terminer
6. Chat / SOS si besoin
7. Finances → Retirer (≥ 1 000 FCFA) ou Recharger
8. Max 5 annulations « légères » : ne joue pas avec
```

---

## 18. Glossaire des boutons (révision rapide)

**Navigation :** Accueil · Courses · Activité · Finances · Disponible · Indisponible · Hors ligne · Prêt à recevoir des courses · Demandes à l'alentour · Voir tout · Voir le trajet sur la carte · Prendre la course · Accepter · Accepter la course · Refuser · Recharger · Retirer · Vue d'ensemble · Transactions · Solde opérationnel · Argent retirables (Portefeuille) · Mon compte · Prise de course · Paramètres généraux · Déconnexion · Formation chauffeur · Modifier mon profil · Enregistrer · Notifications

**Course :** Je suis arrivé · Approchez… · Démarrer la course · Arrivé à destination · Terminer la course · Finalisation… · Signaler un problème · GPS · Msg · Masquer · Infos · Actions · SOS · Messagerie course

**Overlays fréquents :** Position en arrière-plan · Crédit insuffisant · Services suspendus · Fonds insuffisants pour accepter · Confirmer l'utilisation des gains · Aperçu du trajet · Retirer mes gains · Compte suspendu · SOS — Urgence · Annuler la réservation · Signaler un problème

---

## 19. Auto-évaluation ( astu prêt·e ? )

Réponds **oui/non** sans regarder plus haut :

1. Je sais la différence entre **solde opérationnel** et **argent retirables**.  
2. Je sais pourquoi il faut ~**2 000 FCFA** avant **Disponible**.  
3. Je connais l’ordre : **Je suis arrivé** → **Démarrer** → **Arrivé à destination** → **Terminer**.  
4. Je sais à quoi servent **GPS**, **Msg**, **SOS**, **Signaler un problème**.  
5. Je sais que trop d’annulations peut donner **Compte suspendu**.  
6. Je sais demander un retrait seulement à partir de **1 000 FCFA**.

Si tu as **6 × oui**, tu peux conduire avec Dréba en comprenant ce que tu fais.

---

## Note pour formateurs

Ce guide décrit le fonctionnement **tel qu’implémenté** dans l’application Flutter chauffeur (écrans dashboard, course active, wallet, overlays).  
Il ne modifie pas l’application : c’est un support pédagogique externe / interne formation.

En session présentielle, enchaîne :

1. Vocabulaire + deux tiroirs d’argent (10 min)  
2. Démo « passer Disponible » (5 min)  
3. Simulation course active bouton par bouton (15 min)  
4. Finances + retrait (10 min)  
5. Quiz du chapitre 19 (5 min)

---

*Dréba Taxi VTC — Guide formation chauffeur — version documentaire basée sur le code de l’app.*
