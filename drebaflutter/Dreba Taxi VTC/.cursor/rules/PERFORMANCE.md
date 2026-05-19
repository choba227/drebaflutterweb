# Guide de performance Flutter — Dréba VTC

Ce document consigne les bonnes pratiques de performance appliquées au projet et à suivre pour toute évolution.

---

## 1. Gestion d'état — Riverpod

- **Utiliser Riverpod** pour la gestion d'état : `flutter_riverpod` + `riverpod`
- **Providers ciblés** : `ref.watch()` uniquement sur les providers nécessaires pour limiter les rebuilds
- **FirestoreService** : fourni via `firestoreProvider` (singleton partagé)
- **Session** : `clientSessionProvider`, `driverSessionProvider`, `sessionStateProvider`
- **notifySessionChanged()** : appeler après chaque login/logout pour que le routeur re-évalue les redirects

---

## 2. Images distantes — cached_network_image

- **Toujours utiliser** `CachedNetworkImage` ou `CachedNetworkImageProvider` pour les images réseau
- **Ne jamais utiliser** `Image.network()` ou `NetworkImage()` pour les URLs distantes
- Le cache évite les requêtes répétées et améliore la fluidité du scroll

---

## 3. Animations — Rive

- **Rive** (`rive` package) pour les animations vectorielles complexes et performantes
- Alternative légère : `flutter_animate` pour les micro-animations
- Éviter les animations lourdes en `AnimationController` si Rive peut les remplacer

---

## 4. Widgets const

- **Utiliser `const`** partout où possible pour réduire les rebuilds
- Exemples : `const Text()`, `const SizedBox()`, `const Icon()`, `const Padding()`
- Les widgets const ne sont pas recréés lors des rebuilds

---

## 5. Listes et lazy loading

- **ListView.builder** ou **SliverList** pour les listes longues (pas `ListView` avec `children: []`)
- Pagination pour les données volumineuses
- Éviter de construire tous les widgets d’une liste en une fois

---

## 6. Cache d’images (main.dart)

- Configuration du cache global :
  ```dart
  PaintingBinding.instance.imageCache.maximumSize = 100;
  PaintingBinding.instance.imageCache.maximumSizeBytes = 50 * 1024 * 1024; // 50 MB
  ```

---

## 7. Profilage et DevTools

- **Mode profil** : `flutter run --profile` pour mesurer le framerate réel
- **Flutter DevTools** : Performance view pour détecter janks et rebuilds excessifs
- Tester régulièrement sur appareils réels (pas uniquement sur émulateur)

### Utiliser la vue Performance (DevTools)

1. **Lancer l'app en mode profil** : `flutter run --profile`
2. **Ouvrir DevTools** : lien affiché dans la console ou `flutter pub global run devtools`
3. **Onglet Performance** :
   - Cliquer sur **Record** pour capturer une session
   - Interagir avec l'app (scroll, navigation, listes)
   - Arrêter l'enregistrement
4. **Détecter les janks** :
   - **Frame chart** : barres rouges = frames > 16ms (janks)
   - **Timeline** : identifier les opérations coûteuses (build, layout, paint)
   - **Flame chart** : voir la hiérarchie des appels
5. **Optimiser** :
   - Rebuilds excessifs → isoler avec `RepaintBoundary`, `const`
   - Listes lourdes → `ListView.builder`, `cacheExtent`
   - Animations → préférer `transform` et `opacity` (GPU)

---

## 8. Checklist avant release

- [ ] Aucun `Image.network` / `NetworkImage` pour les URLs distantes
- [ ] `const` sur les widgets statiques (SizedBox, Icon, Text si possible)
- [ ] Listes longues avec `ListView.builder` ou `SliverChildBuilderDelegate`
- [ ] `RepaintBoundary` sur les items de liste pour isoler les rebuilds
- [ ] `cacheExtent` sur ListView.builder pour pré-chargement (ex. 200)
- [ ] `notifySessionChanged()` appelé à chaque changement de session
- [ ] Profilage effectué en mode `--profile` + vue Performance DevTools
