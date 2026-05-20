# Propositions d'amélioration — Dréba Taxi VTC

Document de référence produit (mars 2026). Priorisation suggérée : **P0** (bloquant confiance / revenus) → **P1** (différenciation) → **P2** (croissance).

---

## 1. Tarification & transparence (P0)

| Action | Pourquoi |
|--------|----------|
| Afficher **prix estimé + fourchette** avant confirmation (distance palier 0,5 km déjà en place) | Réduit les abandons et litiges |
| Rappeler sur l'écran récap : **mode seul x3**, **nuit 00h–05h +30 %**, **aéroport +1000** | Aligné avec le barème actuel |
| Facture PDF / écran fin de course avec **détail ligne par ligne** (base, km, majorations, commission) | Déjà partiel via `RideInvoice` — généraliser côté client |
| Promo admin **horodatée et plafonnée** | Évite les abus et protège la marge |

---

## 2. Parcours réservation type Uber (P0 → P1)

| Étape | Cible |
|-------|--------|
| Saisie adresses | Autocomplétion rapide, favoris « Maison / Travail », carte plein écran mobile |
| Choix catégorie | Simple / Standard / VIP avec **ETA chauffeur** et prix côte à côte |
| Publication | Salle d'attente claire : « Recherche… », annulation gratuite X min, **un seul CTA** |
| Course active | Timeline d'états : acceptée → en route → arrivé → en course → terminée |
| Fin | Paiement (espèces / mobile money / QR), note + pourboire optionnel, **signalement** en 2 taps |

**Déjà fait récemment :** suppression mode partagé, mode seul seul, partage trajet (lien Maps) sur attente chauffeur.

---

## 3. Chauffeur & qualité de service (P0)

| Action | Statut |
|--------|--------|
| Solde minimum **2000 FCFA** pour accepter | ✅ |
| Blocage compte **5 annulations** ou **5 signalements** | ✅ |
| Tableau de bord **gains du jour / semaine**, taux d'acceptation | À renforcer |
| Formation in-app courte (annulation, politesse, GPS) | P1 |
| Score client visible chauffeur (comme score chauffeur côté client) | P1 |

---

## 4. Matching & disponibilité (P1)

- Rayon de recherche **adaptatif** (ville dense vs périphérie).
- **Relance batch** si aucun chauffeur en 90 s avec message clair au client.
- Priorité chauffeurs **proches + bon score + wallet OK**.
- Notification push **son + vibration** distincte acceptation course.

---

## 5. Paiements & wallet (P0)

- Fin de course : choix moyen de paiement **avant** validation terminée (évite oubli espèces).
- Reçu client + écriture wallet chauffeur **atomique** (transaction Firestore).
- Historique wallet avec **filtres** et export pour support Dréba.
- Dépôt minimum wallet : **WhatsApp / appel** (déjà en place côté chauffeur).

---

## 6. Web & déploiement (P0 ops)

| Plateforme | Point de vigilance |
|------------|-------------------|
| **Vercel** | `vercel.json` à la racine `drebaflutterweb`, build via `scripts/vercel_build.sh` ; en cas de **404**, vérifier Root Directory vide (build à la racine du repo) et redeploy après push |
| **Firebase Hosting** (`testvtc`) | App sous `/app/`, voir `DEPLOY-FLUTTER-WEB.md` |
| Auth / Maps | Domaines Vercel + Firebase dans console Google / Firebase Auth |

---

## 7. Admin & conformité (P1)

- Dashboard : **courses en cours**, chauffeurs bloqués, signalements en attente (déjà amorcé).
- Export CSV réservations / commissions pour compta.
- Politique annulation client vs chauffeur **écrite** dans l'app (CGU courte).

---

## 8. Fidélisation & croissance (P2)

- Codes parrainage client → crédit course.
- Notifications réactivation (« Votre chauffeur préféré est en ligne »).
- Campagnes push ciblées quartiers / aéroport.
- A/B test sur **seuil wallet** et **délai annulation gratuite**.

---

## 9. Qualité release (chaque version)

Checklist manuelle (Android 15 gesture + 3-button, petit écran, clavier formulaire) :

- [ ] Réservation solo → prix cohérent (x3 + nuit si applicable)
- [ ] Client : attente chauffeur, partage trajet, chat
- [ ] Chauffeur : wallet < 2000 → pas d'acceptation ; blocage overlay
- [ ] Web Vercel : login, carte, une réservation test

---

## 10. Roadmap synthétique (3 sprints)

**Sprint A (2 sem.)** — Confiance  
Prix/ETA avant commande, timeline course client, paiement fin de course clarifié, fix déploiement Vercel.

**Sprint B (2 sem.)** — Opérations  
Matching amélioré, stats chauffeur, admin signalements/blocages, tests release matrix Android.

**Sprint C (2 sem.)** — Croissance  
Parrainage, favoris adresses, promos admin, analytics funnel (réservation → course terminée).

---

*Repo Flutter principal déploiement web : `drebaflutterweb`. Copie alignée : `testvtc/drebaflutter`.*
