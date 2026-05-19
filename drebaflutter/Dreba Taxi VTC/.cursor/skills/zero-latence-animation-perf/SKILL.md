---
name: zero-latence-animation-perf
description: Applique la méthode "Zéro latence" pour animations Web et Flutter : mesurer d'abord (DevTools/Lighthouse), animer uniquement transform+opacity (compositor-only), réduire rebuild/repaint, checklist avant livraison, 3 modes perf (High/Medium/Low). Use when optimizing animation performance, eliminating jank, or debugging frame drops.
---

# Méthode "Zéro latence" — Web + Flutter

Objectif : **60 fps constant** (16,67 ms/frame). Ne jamais optimiser au hasard — **mesurer d’abord**.

## Quand appliquer ce skill

- Animations saccadées ou frame drops.
- Avant livraison d’écrans très animés.
- Choix des propriétés à animer (Web ou Flutter).
- Mise en place de stratégie perf selon type d’appareil.

---

## Étape 1 — Mesurer (obligatoire)

| Plateforme | Outils | Cible |
|------------|--------|--------|
| **Web** | Chrome DevTools → Performance (enregistrer 10–20 s) + Lighthouse | Repérer CPU/UI vs GPU/Raster |
| **Flutter** | DevTools → Timeline + Rebuild stats, en **profile/release** | Idem : UI thread vs Raster thread |

**Règle** : Si blocage CPU/UI → logique, rebuild, layout. Si blocage GPU/Raster → peinture, effets, shaders.

---

## Étape 2 — Séparer statique / animé

- Tout ce qui **ne bouge pas** → rendu **une seule fois**.
- Tout ce qui **bouge** → **isolé** (couche ou widget dédié, RepaintBoundary en Flutter).

---

## Étape 3 — Propriétés "GPU-friendly"

### Web (compositor-only or nothing)

**À utiliser** : `transform` (translate3d, scale, rotate), `opacity`.

**À éviter** : `top/left`, `width/height`, `margin/padding`, `box-shadow`, `filter: blur()`.

- `will-change: transform, opacity` **uniquement** sur les éléments animés, **quelques secondes avant** l’animation, puis **retirer** (sinon mémoire).
- Toute animation custom en **requestAnimationFrame**.
- Scroll : **GSAP ScrollTrigger** ou équivalent ; **IntersectionObserver** pour ne pas animer hors écran ; listeners **passive** ; throttle sur scroll.
- **Animation gating** : si `prefers-reduced-motion` ou device faible → moins de blur/ombres/particules.

### Flutter

- Préférer **Transform**, **FadeTransition**, **AnimatedBuilder** plutôt qu’animations qui déclenchent layout/repaint massif.
- **Animer le leaf** : un petit widget en bout d’arbre, pas un parent énorme.

---

## Étape 4 — Rendre moins (pas plus vite)

- Réduire le **nombre** d’éléments animés/peints (virtualisation, clipping minimal).
- Images **optimisées** (AVIF/WebP), tailles réelles, lazy load.
- Web : précharger **uniquement** au-dessus de la ligne de flottaison ; le reste en lazy.
- Vidéos : encodage propre, poster, pas d’autoplay lourd.

---

## Web — Hacks pro

- **React/Next** : animations lourdes en **dynamic import** ; éviter rerender global (memo/selectors).
- **Images** : AVIF/WebP, tailles réelles, lazy load.
- **Vidéos** : poster + pas d’autoplay lourd.

---

## Flutter — Hacks pro

### Rebuild minimal

- `const` partout.
- Découper l’UI en **petits widgets**.
- Riverpod/Bloc : **select** uniquement les champs utiles.

### Repaint minimal

- **RepaintBoundary** autour de Lottie/Rive et des zones animées.
- Éviter **Opacity** sur de grands sous-arbres → préférer **FadeTransition**.
- Éviter **BackdropFilter** (blur) sur grandes surfaces.

### Animations

- **AnimatedBuilder**, **TweenAnimationBuilder** : les plus efficaces.
- **ImplicitlyAnimatedWidgets** pour UI simple.
- **AnimatedContainer** sur arbres complexes : peut être coûteux.

### Listes / scroll

- **ListView.builder** / **SliverList** (jamais Column géante).
- Images : **cached_network_image** + placeholder léger.
- **Shadow budget** : un seul niveau d’ombre léger, pas des dizaines de cartes avec blur.

### Rive / Lottie

- Rive : state machines, **limiter le nombre d’artboards** visibles.
- Lottie : **réduire la complexité** (calques), compresser JSON.
- **Pré-charger** (warm up) pendant splash/loading.

### Calcul lourd

- **compute()** ou **Isolates** pour parsing/tri/JSON.
- **Jamais** de traitement lourd dans **build()**.

---

## Checklist agence avant livraison

### Web

- [ ] Aucune animation sur layout (top/left/width/height)
- [ ] IntersectionObserver sur les sections animées
- [ ] will-change utilisé temporairement uniquement
- [ ] Images en AVIF/WebP + lazy
- [ ] Bundle JS split + defer

### Flutter

- [ ] Profile mode : aucune frame > 16 ms sur les écrans clés
- [ ] RepaintBoundary sur Lottie/Rive + sections animées
- [ ] Listes en builder/slivers
- [ ] Aucun traitement lourd dans build()
- [ ] Assets optimisés + precache

---

## Hack final — 3 modes perf selon device

| Mode | Cible | Animation |
|------|--------|-----------|
| **High** | iPhone récent / Android haut de gamme | Animations complètes |
| **Medium** | Milieu de gamme | Moins de blur/ombres, moins d’éléments animés |
| **Low** | Entrée de gamme | Essentiel seulement (fade/slide) |

Détecter le device et activer le mode adapté → fluide partout.
