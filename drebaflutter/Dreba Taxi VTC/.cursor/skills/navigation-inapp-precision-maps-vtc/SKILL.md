---
name: navigation-inapp-precision-maps-vtc
description: Expertise navigation in-app, fluidité carte, précision GPS (Android/iOS/Web), design map et prise d'adresse pour apps VTC/taxi type Dreba. Utiliser pour améliorer localisation, pins, reverse-geocode, autocomplete, halo de précision, styles de carte, raffinement GPS, ou viser une UX maps supérieure à Uber/Lyft/Bolt sans casser la logique métier.
---

# Navigation in-app, précision localisation & design map (VTC)

Objectif produit : faire de **Taxi Dreba** la référence satisfaction client sur la carte — plus fluide, plus précise, plus lisible qu’Uber, Lyft ou Bolt — **sans altérer** matching, pricing, publication de course, ni le comportement gestuel de la carte.

Référence détaillée : [reference.md](reference.md).

---

## Quand appliquer ce skill

- Améliorer la **précision GPS** (pickup « Ma position », raffinement, streams).
- Redesigner la **carte**, pins A/B, pin central, halo, contrôles zoom / my-location.
- Optimiser la **prise d’adresse** (autocomplete, reverse geocode, libellés).
- Fluidifier la **navigation caméra** (idle, debounce, fit bounds, animations).
- Travailler Android / iOS / **Web** (CORS proxies, WebSettings, permissions).
- L’utilisateur mentionne : précision, localisation, maps, pin, adresse, navigation in-app, Uber-like.

---

## Règle d’or Dreba (non-négociable)

| Toucher librement | Ne jamais casser |
|-------------------|------------------|
| Styles JSON carte, couleurs, pins bitmap, badges, halo, ombres, typo overlays | Lat/lng stockés pour matching / booking |
| Settings GPS plateforme, retries, multi-échantillons, accuracy filter | Flux étapes réservation (1→2→3), validation Niamey |
| Proxy web `/api/geocode`, libellés d’adresse | `onCameraIdle` / debounce / lock coords (comportement) |
| Animations pin / pulse / contrôles | Calcul prix, wallet, publication course |
| Feedback UI précision (mètres, teinte halo) | Bounds métier `MapBounds` |

**Test mental** : si on retire le redesign, le même point GPS et la même adresse métier doivent produire la même course.

---

## 1. Précision localisation (cible < 8–10 m)

### 1.1 Settings par plateforme (obligatoire)

Ne jamais utiliser un `LocationSettings` générique pour le pickup.

| Plateforme | Classe | Accuracy | Options clés |
|------------|--------|----------|--------------|
| Android | `AndroidSettings` | `bestForNavigation` | `intervalDuration` court en raffinement ; **ne pas** `forceLocationManager: true` (Fused est meilleur) |
| iOS | `AppleSettings` | `bestForNavigation` | `activityType: ActivityType.automotiveNavigation` ; `pauseLocationUpdatesAutomatically: false` pendant raffinement |
| Web | `WebSettings` | `best` / `high` | `maximumAge: Duration.zero` pour un fix frais ; proxy geocode |

### 1.2 Pipeline pickup « Ma position » (niveau Uber+)

1. **Warm paint** : `getLastKnownPosition()` → afficher immédiatement le point bleu.
2. **Fresh fix** : `getCurrentPosition` en mode booking (`bestForNavigation`).
3. **Retry si accuracy > 15 m** : attendre 1–1.5 s, nouveau fix, garder le meilleur.
4. **Multi-échantillon** (booking) : jusqu’à 2–3 fixes, sélectionner le `accuracy` minimal.
5. **Raffinement silencieux** (étape 1, tant que « Ma position ») : re-poll périodique ; **activer aussi sur web** (légèrement moins agressif).
6. **Halo = accuracy réelle** : rayon = `accuracy.clamp(16, 90)` ; teinte ambre si > seuil, bleu si bon.
7. **Coordonnées = vérité** ; adresse = libellé affichage uniquement.

### 1.3 Streams

| Contexte | Accuracy | distanceFilter |
|----------|----------|----------------|
| Dashboard chauffeur idle | `high` | 8–10 m |
| Course active / tracking | `bestForNavigation` | 3–5 m |
| Raffinement pickup | one-shot répétés | n/a |

### 1.4 Geocode / adresses

- Native : Google Geocoding direct OK.
- **Web** : toujours `/api/geocode` (CORS) — jamais l’hôte Google depuis le navigateur.
- `region=ne`, `language=fr` ; strip Plus Codes pour libellés humains.
- Autocomplete : biais Niamey + `country:ne` ; résoudre `place_id` → geometry (lat/lng entrée si dispo).

---

## 2. Fluidité navigation carte

- **Debounce** reverse-geocode caméra : 250–400 ms après `onCameraIdle`.
- **Suppress** idle pendant `animateCamera` programmatique.
- **Fit bounds** A→B avec padding ~68–80 ; ne pas voler le contrôle si l’utilisateur a pan manuellement (surtout web).
- Animations caméra : courbes ease-out, durée courte ; pas de rebuild GoogleMap entier à chaque pulse.
- Pulse / markers : throttle ≥ 400 ms ; `RepaintBoundary` autour de la map.
- Pin central : drop animation à l’idle (présence), pas de badges flottants sur le hero map.

---

## 3. Design map (identité Dreba)

Direction visuelle : **taxi doré / routes nettes / lecture urbaine** — pas purple-AI, pas cream-serif, pas dark-glow générique.

### 3.1 Styles JSON

- Light : landscape sable clair, routes contrastées, eau discrète, **labels POI/lieux ON** (précision adresse Niamey).
- Dark : fond charbon, routes lisibles, labels POI ON.
- Economy (réseau faible) : géométrie simplifiée, labels routes ON, précision inchangée.

### 3.2 Pins

- **A / B** : pin goutte (teardrop) ancré `Offset(0.5, 1.0)` — la pointe = coordonnée exacte.
- **Client** : disque bleu + anneau blanc, ancré centre ; halo accuracy.
- **Pin central destination** : tige marque + pointe or Dreba ; ombre sol ; drop à l’idle.
- Couleurs marque : or `#EDAE10` / jaune `#FEC400` ; A vert système ; B rouge système.

### 3.3 Contrôles

- Zoom +/− et my-location : petits, coins, elevation légère, coins 10–12.
- Pas de clutter (stats, chips promo) sur la carte étape 1.

---

## 4. Checklist implantation réservation taxi

Avant de merger une amélioration maps :

- [ ] Settings GPS plateforme-spécifiques (`Android` / `Apple` / `Web`)
- [ ] Pickup raffiné si accuracy > 10 m (native **et** web)
- [ ] Halo lié à `Position.accuracy`
- [ ] Reverse geocode web via proxy
- [ ] Style carte Dreba light/dark appliqué (pas style Google brut si redesign demandé)
- [ ] Pins A/B teardrop + ancre correcte
- [ ] Aucun changement des payloads `pickupLocation` / `destinationLocation` / pricing
- [ ] Gestes, locks, `MapBounds`, debounce idle inchangés fonctionnellement
- [ ] `flutter analyze` sur fichiers touchés sans erreur bloquante

---

## 5. Fichiers Dreba à privilégier

| Fichier | Rôle |
|---------|------|
| `lib/core/services/location_service.dart` | GPS + reverse geocode |
| `lib/core/services/address_search_service.dart` | Autocomplete / geocode |
| `lib/core/config/google_maps_config.dart` | Styles JSON + clés |
| `lib/core/utils/map_uber_style_helper.dart` | Pins A/B/client |
| `lib/core/widgets/modern_map_widget.dart` | Wrapper carte partagé |
| `lib/features/reservation/.../reservation_uber_flow_page.dart` | Étape 1 pin + raffinement |
| `api/geocode.js` | Proxy web |

---

## 6. Ce qui bat Uber / Bolt (leviers réalistes)

1. **Feedback précision honnête** (halo + mètres) — beaucoup d’apps le cachent.
2. **Raffinement actif pendant le choix destination** — pickup qui s’améliore sans bloquer.
3. **Web de premier classe** (proxy + WebSettings + raffinement) — Uber web est souvent moins bon.
4. **Ancrage pin teardrop** — perception de précision supérieure.
5. **POI labels conservés** à Niamey — landmarks > pure géométrie rue.
6. **Identité visuelle locale** (or taxi Dreba) — reconnaissance immédiate vs clone Uber gris.

Pour algorithmes, seuils et snippets, voir [reference.md](reference.md).
