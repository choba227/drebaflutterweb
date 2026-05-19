---
name: regles-or-animation-web-flutter
description: Applique les règles d'or d'optimisation animation Web et Flutter : budget 16.67ms/frame, 3 causes de lag (UI thread, assets lourds, effets coûteux), mesurer avant d'optimiser, transform+opacity only, RepaintBoundary, listes builder, assets optimisés. Use when auditing animated UIs, fixing jank, or applying performance best practices.
---

# Règles d'or — Animation Web + Flutter

Règles communes et optimisations ciblées pour **animations fluides** (60 fps = 16,67 ms/image ; 120 fps = 8,33 ms).

## Quand appliquer ce skill

- Audit de perf sur des écrans animés.
- Correction de saccades ou de frames > 16 ms.
- Choix des propriétés CSS ou des widgets Flutter à animer.
- Mise en place de bonnes pratiques animation.

---

## Règles communes (Web + Flutter)

### A. Budget par frame

- **60 fps** = **16,67 ms** par image.
- **120 fps** = 8,33 ms.
- Tout dépassement = saccades.

### B. Les 3 causes #1 de lag

1. **Trop de travail sur le thread UI** (layout/rebuild/repaint en Flutter ; main thread en Web).
2. **Images / assets trop lourds** (PNG énormes, vidéos mal encodées, shaders non warm).
3. **Trop d’effets coûteux** (blur, grosses ombres, clips complexes, filtres, blend modes).

### C. Mesurer avant d’optimiser

- **Web** : Lighthouse, onglet Performance Chrome, WebPageTest.
- **Flutter** : DevTools (Timeline, Raster, Rebuild stats), **profile / release** (pas debug).

---

## Web — Optimisation animations

### A. Propriétés à privilégier / éviter

**À utiliser** : `transform` (translate3d, scale, rotate), `opacity` → GPU friendly.

**À éviter** : `width/height`, `top/left`, `margin/padding` (layout/reflow), `box-shadow` (surtout flou), `filter: blur()`.

- `will-change: transform, opacity` avec **parcimonie** (sinon mémoire).

### B. Méthodes anti-latence

- **requestAnimationFrame** pour toute animation JS custom.
- **Throttle / debounce** sur scroll et resize.
- **Listeners passifs** : `{ passive: true }` sur scroll/touch.
- **IntersectionObserver** : déclencher les animations **uniquement quand visible**.
- Viser des **animations compositor-only** (transform/opacity).

### C. Librairies (selon usage)

- **GSAP** : robuste et performant pour animations complexes.
- **Framer Motion** (React) : très bon ; éviter la sur-utilisation.
- **Lottie-web** : vectoriel ; attention au poids JSON.
- **Rive Web** : interactif, souvent plus propre que Lottie.
- **Three.js** : 3D avec budget perf sérieux.

### D. Assets

- Images : **AVIF/WebP**, `srcset` responsive, **lazy-load**.
- Vidéos : encodage propre (H.264/H.265/AV1), posters, autoplay seulement si utile.
- Fonts : `font-display: swap`, subset, preload des polices critiques.

### E. WordPress (si applicable)

- **Cache** : LiteSpeed Cache ou WP Rocket, FlyingPress.
- **Scripts / assets** : Perfmatters, Asset CleanUp (charger CSS/JS seulement où nécessaire), Autoptimize.
- **Images** : ShortPixel / Imagify / Smush (compression + WebP/AVIF).
- **CDN / edge** : Cloudflare (cache, Brotli, HTTP/3, image resizing si dispo).

### F. Méthode pro Web

1. Audit Lighthouse / DevTools.
2. Réduire le bundle JS (code splitting).
3. Convertir images lourdes (AVIF/WebP).
4. Remplacer animations layout par **transform/opacity**.
5. Déclencher animations **seulement on-screen**.
6. Re-tester.

---

## Flutter — Optimisation animations

### A. Outils

- **Flutter DevTools** : Timeline (frames > 16 ms), part **Raster** vs **UI** (GPU vs logique).
- Tester en **profile / release**, pas en debug.

### B. Réduire les rebuilds

- **const** partout où possible.
- Découper en **petits widgets**.
- **Selector**, Riverpod **select** : ne rebuild que le nécessaire.
- Éviter **setState()** au niveau trop haut.

### C. Limiter les repaints

- **RepaintBoundary** autour des zones animées.
- Éviter **Opacity** sur gros sous-arbres → préférer **FadeTransition** + AnimatedBuilder.
- Attention à **ClipPath**, **BackdropFilter** (blur), ombres lourdes.

### D. Animations efficaces

- **AnimatedBuilder**, **TweenAnimationBuilder** : très performants.
- **AnimationController** : ok ; ne pas animer toute la page si seul un petit élément bouge.
- Listes : éviter animations simultanées massives.

### E. Listes et scroll

- **ListView.builder** / **SliverList** (jamais Column géante).
- **cacheExtent** raisonnable (pas trop grand).
- Éviter scrolls imbriqués.
- Images réseau : **toujours** en cache.

### F. Images / Lottie / Rive

- **cached_network_image** + **flutter_cache_manager**.
- **lottie**, **rive** (souvent plus fluide pour interactif + state machine).
- **flutter_animate**, **animations** (Material motion).
- Shaders : premier affichage peut stutter (compilation) → réduire effets au démarrage ou **precache** via splash.

### G. Plateforme

- Tester sur **appareils cibles** (Android milieu de gamme).
- Android : éviter surcharge GPU ; layouts simples.
- iOS : attention aux blur et ombres énormes.

### H. Méthode Flutter "anti-latence"

1. Lancer en **profile/release**.
2. DevTools : identifier si **UI** ou **Raster** est en rouge.
3. **UI rouge** → réduire rebuilds, logique, setState, découper widgets.
4. **Raster rouge** → réduire blur/ombres/clips, RepaintBoundary, simplifier le visuel.
5. Optimiser images (taille, cache, preload).
6. Re-tester.

---

## Architecture pour applis très animées

- **Écran** = composition de couches :
  - **Fond statique** → jamais rebuild.
  - **Couche animée isolée** → RepaintBoundary.
  - **Couche UI** (boutons, texte) → légère.
- **State** : Riverpod/Bloc avec règle **ne rebuild que ce qui change**.
- **Assets** : Rive/Lottie pour le motion design ; Flutter natif pour micro-interactions.
