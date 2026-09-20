# Référence détaillée – Fluidité Web/Flutter (méthodes inspirées Alibaba)

> Ce fichier complète [SKILL.md](SKILL.md). Il détaille les techniques génériques de préchargement, timing et animation évoquées dans le skill. Les noms de fichiers/classes concrets (`GdmTiming`, `gdm_theme.dart`, `ANALYSE_HTML_ALIBABA.md`, etc.) viennent d'un autre projet GDM et sont absents de ce dépôt : à adapter avant réutilisation littérale ici.

## Pourquoi s'inspirer d'Alibaba (et de sites e-commerce à très fort trafic)

Les sites à très fort trafic (Alibaba, Amazon, Tmall) optimisent agressivement le **temps avant premier rendu utile** et la **perception de fluidité**, car chaque 100 ms de latence mesurée impacte directement la conversion. Les techniques ci-dessous sont génériques et transposables à n'importe quelle stack web/Flutter.

## 1. Preload / Prefetch — détail

| Directive | Usage | Impact |
|---|---|---|
| `dns-prefetch` | Résoudre le DNS d'un domaine tiers à l'avance | Réduit la latence de connexion initiale |
| `preconnect` | DNS + TCP + TLS handshake à l'avance | Utile pour API/CDN critiques (Firebase, Maps, paiement) |
| `preload` | Télécharger une ressource critique avant qu'elle soit référencée | Accélère LCP (image hero, police, CSS critique) |
| `prefetch` | Télécharger une ressource probablement utile plus tard (navigation suivante) | Accélère les pages suivantes sans bloquer la page courante |
| `modulepreload` | Précharger un module JS ES | Utile avec bundlers modernes (Vite) |

Règle générale : ne précharger que 2-4 ressources vraiment critiques above-the-fold ; un excès de `preload` sature la bande passante et ralentit le rendu initial.

## 2. Timing analytics — schéma de données

Objet `_timing` (web) ou équivalent Dart, structure conseillée :

```json
{
  "body_start": 1710000000000,
  "dom_ready": 1710000000180,
  "first_paint": 1710000000260,
  "first_frame_ms": null
}
```

- **body_start** : marqueur posé au tout début du `<body>`, avant tout script lourd.
- **dom_ready** : posé sur `DOMContentLoaded`.
- **first_paint** : posé dans le premier `requestAnimationFrame` après `dom_ready` (proxy fiable de FCP sans dépendre de la Paint Timing API, qui n'est pas supportée partout).
- Envoyer ces valeurs à l'outil d'analytics existant (Firebase Analytics, Vercel Analytics, GA4) comme événement `page_timing`/`app_timing`, jamais en bloquant le thread principal (fire-and-forget, `try/catch`).

## 3. Transitions — grille de durées/courbes

Grille alignée web ↔ Flutter pour garder la même "texture" de mouvement partout :

| Nom | Durée | Usage typique |
|---|---|---|
| `fast` / `--transition-duration-fast` | 150ms | Hover, feedback tactile, micro-interactions |
| `normal` / `--transition-duration-normal` | 220ms | Changement de fond, apparition de carte, fade standard |
| `slow` / `--transition-duration-slow` | 320ms | Transition de page, modale, drawer |
| `page` | 300ms | Navigation entre écrans (spécifique Flutter) |
| `micro` | 200ms | Petites animations d'état (ex. bouton like) |

Courbes : préférer des easing "out" (`easeOutCubic`/`cubic-bezier(0.25,0.46,0.45,0.94)`) pour les apparitions (sensation rapide puis douce), et "in-out" pour les mouvements qui vont d'un point A à un point B (drawer, carousel).

## 4. Accessibilité et réduction de mouvement

- Toujours respecter `prefers-reduced-motion` (web) et `MediaQuery.disableAnimations` (Flutter) : remplacer les transitions par des changements instantanés ou des fades très courts (<100ms), jamais par des animations complexes.
- Le skip link doit être le **premier élément focusable** du DOM, avant tout header sticky ou bandeau promotionnel.
- Les indicateurs de chargement (spinners, skeletons) doivent aussi respecter `reduce motion` (préférer un skeleton statique à une animation de pulsation continue si l'utilisateur a activé cette préférence).

## 5. Prefetch d'images en Flutter — logique de décision

Ordre de décision suggéré pour un préchargeur d'images (`prefetchImages`) :

1. Si `dataSaverEnabled` est vrai → ne précharger que la 1ère image (ou aucune).
2. Sinon, si connexion mobile (non WiFi) → limiter à `maxCount` réduit (ex. 3).
3. Sinon (WiFi) → précharger jusqu'à `maxCount` (ex. 6-10) images visibles au premier scroll.
4. Toujours utiliser `precacheImage` avec un `ImageProvider` réseau qui met en cache (éviter de retélécharger au scroll).

## 6. Checklist de mise en œuvre

- [ ] `preconnect`/`dns-prefetch` posés pour les domaines critiques (Firebase, Maps, paiement)
- [ ] `preload` limité aux ressources réellement above-the-fold
- [ ] Timing `body_start` → `dom_ready` → `first_paint` envoyé à l'analytics sans bloquer le rendu
- [ ] Durées/courbes de transition alignées entre web et Flutter (même grille)
- [ ] `prefers-reduced-motion` / `disableAnimations` respectés partout où il y a une animation
- [ ] Skip link + focus visible testés au clavier (Tab dès le chargement de la page)
