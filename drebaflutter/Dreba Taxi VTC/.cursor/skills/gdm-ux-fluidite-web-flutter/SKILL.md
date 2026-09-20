---
name: gdm-ux-fluidite-web-flutter
description: Applique les méthodes de fluidité, transitions, timing et preload (inspirées Alibaba) pour le web (HTML/CSS/JS) et Flutter dans les projets GDM. Utiliser lors d'optimisation performance, d'ajout d'animations, de preload/prefetch, de timing analytics, d'accessibilité clavier ou lorsque l'utilisateur mentionne fluidité, LCP, time to first frame, transitions cohérentes web/Flutter.
---

# GDM UX – Fluidité, transitions et méthodes Web / Flutter

Guide des **méthodes, plugins et bonnes pratiques** pour une expérience fluide (web + Flutter), alignées entre les deux plateformes.

---

## Quand appliquer ce skill

- Optimisation du **premier rendu** (LCP, time to first frame).
- Ajout ou unification des **transitions / animations** (durées, courbes).
- Mise en place du **timing** (body_start, first_paint, dom_ready) pour analytics.
- **Preload / prefetch** (CSS, images, scripts, assets Flutter).
- **Accessibilité** (skip link, focus visible, réduire les animations).
- Aligner le comportement **web** et **Flutter** (mêmes durées, même philosophie).

---

## 1. Web (HTML / CSS / JS)

### 1.1 Preload et connexions anticipées

Dans le `<head>` :

```html
<!-- Connexions anticipées (CDN, API, Firebase) -->
<link rel="dns-prefetch" href="//www.gstatic.com">
<link rel="preconnect" href="https://www.gstatic.com" crossorigin>

<!-- Preload ressources critiques (CSS, image hero, première bannière) -->
<link rel="preload" href="/styles.css" as="style">
<link rel="preload" href="/Images/hero.jpg" as="image">
<link rel="preload" href="/Images/banner-first.jpeg" as="image">
```

- **preload** : CSS critique, image hero, première image above-the-fold (LCP).
- **prefetch** (optionnel) : scripts pour écrans suivants, en `as="script"`.
- **dns-prefetch** + **preconnect** : domaines des scripts (Firebase gstatic, ImgBB, Supabase, etc.).

### 1.2 Timing (équivalent Alibaba _timing)

Juste après `<body>` :

```html
<script>window._timing = window._timing || {}; window._timing.body_start = Date.now();</script>
```

Après DOM prêt + premier paint (script inline ou dans app.js) :

```js
function markReady() {
  window._timing.dom_ready = Date.now();
  requestAnimationFrame(function() {
    window._timing.first_paint = window._timing.first_paint || Date.now();
    if (window.va) try { window.va('event', { name: 'page_timing', data: window._timing }); } catch (e) {}
  });
}
if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', markReady);
else markReady();
```

### 1.3 Variables CSS (transitions)

Dans `:root` :

```css
--transition-duration-fast: 150ms;
--transition-duration-normal: 220ms;
--transition-duration-slow: 320ms;
--ease-out-smooth: cubic-bezier(0.25, 0.46, 0.45, 0.94);
--ease-in-out-smooth: cubic-bezier(0.4, 0, 0.2, 1);
```

Utiliser ces variables pour `transition` (body, carousel, boutons). Classe utilitaire pour fond :

```css
.gdm-bg-transition {
  transition: background-image var(--transition-duration-normal) var(--ease-out-smooth);
}
@media (prefers-reduced-motion: reduce) { .gdm-bg-transition { transition: none; } }
```

### 1.4 Accessibilité

- **Skip link** : `<a href="#main-content" class="skip-link">Aller au contenu principal</a>` en premier dans le body ; style : masqué par défaut, visible au `:focus`, `position: absolute; transform: translateY(-100%)` puis `translateY(0)` au focus.
- **Main** : `<main id="main-content" tabindex="-1">` pour recevoir le focus après le skip link.
- **Focus visible** : `:focus { outline: none; }` puis `:focus-visible { outline: 2px solid var(--accent-color); outline-offset: 2px; }` sur liens, boutons, inputs.

### 1.5 Scripts et événements

- Charger les scripts en **defer** (ou async si indépendants).
- Pour scroll/touch/wheel : utiliser **listeners passifs** quand possible : `addEventListener('scroll', fn, { passive: true })`.
- Service Worker pour cache shell + images (PWA).

---

## 2. Flutter

### 2.1 Timing (GdmTiming)

- **Au tout début de `main()`** : `GdmTiming.recordAppStart();`
- **Dans le builder de MaterialApp** : envelopper l'arbre avec `GdmTimingBridge(child: ...)`. Ce widget appelle après le premier frame :
  - `GdmTiming.recordFirstFrame()`
  - `GdmTiming.precacheCriticalAssets(context)` (logo/assets critiques)

Données disponibles : `GdmTiming.timeToFirstFrameMs`, `GdmTiming.toAnalyticsParams()`. Callback optionnel pour Firebase Analytics :

```dart
GdmTiming.onFirstFrameRecorded = (params) {
  FirebaseAnalytics.instance.logEvent(
    name: 'app_timing',
    parameters: params.map((k, v) => MapEntry(k, v?.toString() ?? '')),
  );
};
```

### 2.2 Durées et courbes (gdm_theme.dart)

- **GdmDurations** (aligné web) : `fast` 150 ms, `normal` 220 ms, `slow` 320 ms, `page` 300 ms, `micro` 200 ms.
- **GdmCurves** : `easeOutSmooth` (= Curves.easeOutCubic), `easeInOutSmooth` (= Curves.easeInOutCubic).

À utiliser partout pour rester cohérent :

```dart
AnimatedContainer(
  duration: GdmDurations.normal,
  curve: GdmCurves.easeOutSmooth,
  // ...
)
```

Les transitions de page utilisent déjà `GdmCurves.easeOutSmooth` via `gdmPageTransitionsTheme`.

### 2.3 Prefetch images et precache

- **ImagePrefetcher.prefetchImages(context, urls, dataSaverEnabled: ..., maxCount: 6)** : précharge les premières URLs de la liste (selon WiFi/mobile/data saver). Utiliser sur HomeScreen, ProductListScreen, détail, favoris.
- **GdmTiming.precacheCriticalAssets(context)** : précharge le logo (appelé par GdmTimingBridge après le 1er frame).

### 2.4 Autres

- **Cache images** : `PaintingBinding.instance.imageCache` (maxSize, maximumSizeBytes) ; adapter selon data saver dans un widget type _ImageCacheTuner.
- **Réduire les animations** : `TickerMode(enabled: !reduceMotion)` avec `MediaQuery.disableAnimations` et dataSaverEnabled.
- **progressIndicatorTheme** : dans le thème (couleur primaire + circularTrackColor) pour des indicateurs de chargement homogènes.

---

## 3. Récap rapide

| Objectif        | Web                                                                 | Flutter                                                                 |
|-----------------|---------------------------------------------------------------------|-------------------------------------------------------------------------|
| Timing          | `_timing.body_start`, `dom_ready`, `first_paint` + script           | `GdmTiming.recordAppStart()` + `GdmTimingBridge` → `recordFirstFrame()` |
| Preload         | `rel="preload"` CSS, image hero, 1ère bannière                      | `GdmTiming.precacheCriticalAssets()` après 1er frame                    |
| Prefetch        | `rel="prefetch"` scripts idle                                      | `ImagePrefetcher.prefetchImages()` (réseau + data saver)                 |
| Transitions     | Variables CSS `--transition-duration-*`, `--ease-out-smooth`        | `GdmDurations` + `GdmCurves`                                            |
| Accessibilité   | Skip link, `#main-content`, `:focus-visible`                       | (géré par Material)                                                     |
| Réduire motion  | `@media (prefers-reduced-motion: reduce)`                           | `TickerMode(enabled: !reduceMotion)`                                    |

---

## 4. Fichiers de référence projet GDM

> ⚠️ **Note projet** : ces chemins proviennent d'un autre projet GDM et n'existent pas dans ce dépôt Dréba Taxi VTC (`GdmTiming`, `gdm_theme.dart`, `ImagePrefetcher` sont introuvables dans `lib/`). Les méthodes ci-dessus restent valables comme guide générique ; adapter les noms de classes/fichiers à l'équivalent réel du projet courant (ex. un futur `AppTiming`/`AppTheme` dans `lib/utils/` ou `lib/theme/`) avant de coder en dur ces références.

- **Web** : `index.html` (preload, timing, skip link), `styles.css` (variables, skip-link, gdm-bg-transition, focus-visible).
- **Flutter** : `lib/utils/gdm_timing.dart`, `lib/theme/gdm_theme.dart` (GdmDurations, GdmCurves), `lib/utils/image_prefetcher.dart`.
- **Docs** : `ANALYSE_HTML_ALIBABA.md`, `ADAPTATION_GDM_ALIBABA.md`, `gdmny_flutter/METHODES_ALIBABA_FLUTTER.md`.

Pour le détail des techniques Alibaba (plugins, modules, CDN), voir [reference.md](reference.md) dans ce skill.
