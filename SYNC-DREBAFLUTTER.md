# Synchroniser testvtc ↔ drebaflutterweb

## Rôles des dépôts

| Dépôt | Rôle |
|-------|------|
| **drebaflutterweb** | App Flutter (Android + Web + Vercel) — **source de vérité** |
| **testvtc** | Site vitrine HTML, admin, Firebase Hosting `/app/`, **copie** de l’app sous `drebaflutter/` |

## Synchronisation (Windows PowerShell)

À lancer après chaque série de modifications Flutter dans **drebaflutterweb** :

```powershell
$src = "C:\Users\T460s\Documents\GitHub\drebaflutterweb\drebaflutter\Dreba Taxi VTC"
$dst = "C:\Users\T460s\Documents\GitHub\testvtc\drebaflutter\Dreba Taxi VTC"

robocopy $src $dst /MIR /XD build .dart_tool .gradle .idea android\.gradle ios\Pods /XF *.iml /NFL /NDL /NJH /NJS

# Fichiers racine utiles (hors lib déjà copié par robocopy)
Copy-Item -Force "C:\Users\T460s\Documents\GitHub\drebaflutterweb\CONFIG-DOMAINES-WEB.md" "C:\Users\T460s\Documents\GitHub\testvtc\CONFIG-DOMAINES-WEB.md"
```

`/MIR` reflète la source vers la destination (supprime dans `testvtc` ce qui n’existe plus dans `drebaflutterweb`). Exclut les dossiers de build pour aller plus vite.

## Fichiers à ne pas confondre

| Fichier | drebaflutterweb | testvtc |
|---------|-----------------|---------|
| `vercel.json` (racine repo) | Oui — build Flutter | Non — `vercel.json` racine = site HTML |
| `vercel.json` dans `Dreba Taxi VTC/` | Config app | Copie identique |
| `firebase.json` (racine) | Non | Oui — hosting site + `/app/` |

## Workflow recommandé

1. Coder dans **drebaflutterweb** (`drebaflutter/Dreba Taxi VTC/`)
2. Tester / déployer Vercel depuis **drebaflutterweb**
3. Lancer le script robocopy ci-dessus
4. Commit **drebaflutterweb** puis **testvtc** séparément
5. Déployer le site : `firebase deploy` depuis **testvtc** si besoin vitrine + `/app/`

## Vérification rapide

```powershell
$srcLib = "...\drebaflutterweb\drebaflutter\Dreba Taxi VTC\lib"
$dstLib = "...\testvtc\drebaflutter\Dreba Taxi VTC\lib"
(Get-ChildItem $srcLib -Recurse -Filter *.dart).Count
(Get-ChildItem $dstLib -Recurse -Filter *.dart).Count
# Les deux nombres doivent être identiques (162 fichiers au dernier alignement).
```
