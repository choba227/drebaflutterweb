# Admin Testvtc — Litiges courses

Page à copier dans le dépôt **testvtc** (racine hosting Firebase) :

```text
admin-testvtc/admin-litiges.html  →  testvtc/admin-litiges.html
```

Puis déployer le hosting testvtc.

> Le dépôt `choba227/testvtc` n’est pas accessible au Cloud Agent : copie manuelle ou sync via `scripts/sync_flutter_to_testvtc.ps1` + commit côté testvtc.

## Fonctionnalités

- Liste temps réel des `paymentDisputes` (chauffeur + client)
- Filtres : en attente / résolus / tous
- Actions : favoriser chauffeur (facture → paid), favoriser client (cancelled), clôturer
- Notes admin persistées
- **Toasts** live sur `adminNotifications` (`driver_ride_dispute`, `payment_dispute`, `dispute_resolved`)

## Accès

Connexion email/mot de passe Firebase Auth (compte admin projet `testvtc-3ba2b`).

URL : `https://<domaine-testvtc>/admin-litiges.html`
