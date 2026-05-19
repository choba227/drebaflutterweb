# Référence — Stack Ultra Pro (détail)

## Web — Animation Engines PRO

- **GSAP** (GreenSock) — standard industrie
- **GSAP ScrollTrigger** — scroll fluide
- **Rive Web Runtime** — interactif temps réel GPU
- **Three.js / WebGL** — 3D
- **Babylon.js** — 3D lourde
- **Lottie Web** — motion design vectoriel
- **Framer Motion** (React), **Motion One**, **Anime.js**, **Popmotion**

## Web — Performance

- **Cache** : Cloudflare Enterprise, Fastly, Akamai
- **Réseau** : Brotli, HTTP/3, QUIC
- **Bundle** : Vite, ESBuild, Turbopack, SWC
- **Chargement** : Intersection Observer, React Suspense, Web Workers, Service Workers

## WordPress (si applicable)

- **Cache** : WP Rocket, FlyingPress, LiteSpeed Cache
- **Scripts** : Perfmatters, Asset CleanUp PRO
- **Images** : ShortPixel, Imagify, Optimole, Cloudflare Image Resizing
- **Monitoring** : New Relic, Datadog RUM, Sentry Performance

## Flutter — Animation & rendu

- **Rive**, **Lottie**, **AnimationController** natif
- **flutter_animate**, **simple_animations**, **flare_flutter**, **animated_widgets**
- **Impeller**, Skia, Metal (iOS), Vulkan (Android)
- **State** : Riverpod, Bloc, GetX
- **Images** : cached_network_image, flutter_cache_manager, precacheImage
- **Outils** : Flutter DevTools, Firebase Performance, Sentry, AppDynamics

## Graphics / GPU

- **Temps réel** : Unity, Unreal Mobile, Godot
- **Shaders** : Shader Warmup Flutter, SkSL precompile, Metal Shader Tools, Vulkan profiling

## Infra

- **Hosting** : AWS CloudFront + Lambda Edge, Google Cloud CDN + Cloud Run, Azure Front Door
- **Edge** : Cloudflare Workers, Vercel Edge Functions, Netlify Edge
- **Streaming** : Wowza, AWS IVS, Mux, Cloudflare Stream, Red5 Pro, Ant Media Server
- **Monitoring** : Grafana + Prometheus, Elastic APM, Datadog, Sentry Full Stack

## Optimisations « secrètes » agences

**Web** : GPU-only (transform + opacity), preload animations, code splitting des bundles, virtualisation des animations.

**Flutter** : RepaintBoundary sur zones animées, Isolate pour calcul lourd, CustomPainter optimisé, shader precache.

**Device** : 3 modes — High (animations complètes), Medium (moins de blur/ombres), Low (fade/slide seulement).
