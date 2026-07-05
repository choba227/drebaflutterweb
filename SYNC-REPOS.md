# Alignement drebaflutterweb ↔ testvtc

| Dépôt | Rôle |
|-------|------|
| **drebaflutterweb** | Source de vérité pour l’app Flutter + déploiement **Vercel** |
| **testvtc** | Site vitrine, admin, Firebase Hosting `/app/`, copie **miroir** de l’app Flutter |

## Synchroniser testvtc après des changements Flutter

Depuis **drebaflutterweb** (PowerShell) :

```powershell
.\scripts\sync_flutter_to_testvtc.ps1
```

Ou avec un autre chemin testvtc :

```powershell
.\scripts\sync_flutter_to_testvtc.ps1 -TestvtcRoot "D:\GitHub\testvtc"
```

Le script copie `drebaflutter/Dreba Taxi VTC/` et les docs `CONFIG-DOMAINES-WEB.md`, `PROPOSITIONS-AMELIORATION-PRODUIT.md`.

**Exclus** : `build/`, `.dart_tool/`, `node_modules/`, caches Gradle.

## Workflow recommandé

1. Développer / corriger dans **drebaflutterweb**
2. Tester build web ou Vercel
3. Lancer `sync_flutter_to_testvtc.ps1`
4. Commit **drebaflutterweb** puis **testvtc** séparément

## Accès GitHub (Cloud Agent / CI)

Le dépôt **testvtc** doit être accessible au même compte d’intégration que **drebaflutterweb** :

1. GitHub → **Settings** → **Applications** → **Cursor** (ou l’app Cloud Agent utilisée)
2. **Repository access** → ajouter **`choba227/testvtc`**
3. Ou : dans **drebaflutterweb** → **Settings** → **Secrets** → ajouter :
   - `TESTVTC_REPO_URL` = `https://github.com/choba227/testvtc.git`
   - `TESTVTC_GITHUB_TOKEN` = PAT avec droit `repo` sur testvtc

Sync manuelle du service worker (Linux / CI) :

```bash
TESTVTC_REPO_URL=https://github.com/choba227/testvtc.git \
TESTVTC_GITHUB_TOKEN=<votre_pat> \
./scripts/sync_sw_to_testvtc.sh
```

Sur Windows, `.\scripts\sync_flutter_to_testvtc.ps1` copie aussi `site-assets/sw.js` → racine testvtc.

## Fichiers hors sync automatique

- Racine **testvtc** : `index.html`, `admin-dashboard.html`, `firebase.json` (hosting vitrine)
- Racine **drebaflutterweb** : `vercel.json` (build Flutter à la racine)

Ne pas confondre les deux `vercel.json` : celui de testvtc sert le **site HTML**, celui de drebaflutterweb sert l’**app Flutter**.
