---
name: stack-ultra-pro-animation
description: Recommande et applique la stack "Ultra Pro" pour expériences animées niveau Netflix/Apple/Tesla : Web (GSAP, Rive, Vite, Cloudflare), Flutter (Rive, Riverpod, Impeller), Infra (CDN, Edge, streaming Wowza/IVS/Mux), GPU/shaders. Use when choosing or implementing high-end animation stack, streaming apps, or cinematic-style Web/Flutter experiences.
---

# Stack Ultra Pro — Web + Flutter + Infra + Animation

Stack recommandée pour expériences animées **niveau cinéma / Tesla / Apple**.

## Quand appliquer ce skill

- Choix de librairies d’animation (Web ou Flutter).
- Mise en place d’infra (CDN, edge, streaming vidéo).
- Projets avec beaucoup d’animations ou de streaming.
- Objectif « zéro latence » / 60 fps constant.

Référence détaillée : [reference.md](reference.md).

---

## 1. Web — Stack Ultra Pro

| Domaine | Choix recommandés |
|--------|--------------------|
| **Animation** | GSAP (+ ScrollTrigger), Rive Web, Lottie Web ; 3D : Three.js, Babylon.js |
| **Micro-interactions** | Framer Motion (React), Motion One, Anime.js |
| **Rendu** | WebGL, WebGPU, Canvas Offscreen, `requestAnimationFrame` maîtrisé |
| **Perf / build** | Vite, ESBuild, Turbopack, SWC |
| **Cache / réseau** | Cloudflare, Fastly, Brotli, HTTP/3, QUIC |
| **Chargement** | Intersection Observer, React Suspense, Web Workers, Service Workers |

**Combo recommandée** : GSAP + Rive + (Three.js si 3D) + Cloudflare + Vite + Workers.

---

## 2. Flutter — Stack Ultra Pro

| Domaine | Choix recommandés |
|--------|--------------------|
| **Animation** | Rive, Lottie, `AnimationController` natif ; libs : `flutter_animate`, `simple_animations` |
| **Rendu** | Impeller, Skia, Metal (iOS), Vulkan (Android) |
| **State** | Riverpod, Bloc, GetX (éviter rebuild massif) |
| **Images** | `cached_network_image`, `flutter_cache_manager`, `precacheImage` |
| **Perf / monitoring** | Flutter DevTools, Firebase Performance, Sentry, AppDynamics |
| **GPU / shaders** | Shader warmup, SkSL precompile, Metal/Vulkan profiling |

**Combo recommandée** : Rive + Riverpod + `cached_network_image` + Impeller + Firebase Perf + Sentry.

---

## 3. Infra — CDN, Edge, Streaming

| Domaine | Solutions |
|--------|-----------|
| **Hosting / CDN** | AWS CloudFront + Lambda Edge, Google Cloud CDN + Cloud Run, Azure Front Door |
| **Edge** | Cloudflare Workers, Vercel Edge, Netlify Edge |
| **Streaming vidéo** | Wowza, AWS IVS, Mux, Cloudflare Stream, Red5 Pro, Ant Media Server |
| **Monitoring** | Grafana + Prometheus, Elastic APM, Datadog, Sentry Full Stack |

Pour **licence TV + streaming mondial** : privilégier Wowza, AWS IVS, Mux ou Cloudflare Stream.

---

## 4. Règles techniques rapides

- **Web** : animations en **transform + opacity** uniquement (compositor-only) ; pas de `top/left/width/height` pour les animations.
- **Flutter** : **RepaintBoundary** autour des zones animées (Lottie/Rive) ; listes en `ListView.builder` / Slivers ; pas de calcul lourd dans `build()`.
- **Secret perf** : architecture + assets optimisés + séparation des threads ; pas seulement des plugins.

---

## Liens

- Détail des librairies et produits : [reference.md](reference.md).
