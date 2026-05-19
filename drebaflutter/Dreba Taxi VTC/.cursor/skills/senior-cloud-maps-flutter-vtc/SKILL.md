---
name: senior-cloud-maps-flutter-vtc
description: Expert guidance for Google Cloud Workflows APIs, Google Cloud application development, Google Maps Platform (senior level), Uber-style ride-sharing/VTC architecture, and Flutter. Use when building VTC/taxi apps, integrating Maps or Directions, orchestrating with Workflows, designing microservices for ride-sharing, or developing Flutter mobile/web apps with Firebase and Maps.
---

# Senior Cloud, Maps & Flutter VTC

Expertise combinée : Workflows Google Cloud, développement d’applications Google Cloud, Google Maps Platform, architecture type Uber/VTC, Flutter.

## Quand appliquer ce skill

- Intégration **Google Maps** (cartes, itinéraires, Places, Geocoding) dans Flutter ou autre client.
- Orchestration **Google Cloud Workflows** (syntaxe, connecteurs, exécutions, appels HTTP/Google APIs).
- Conception ou refactor **microservices** pour VTC / ride-sharing (services métier, événements, stockage).
- Développement d’**applications** sur Google Cloud (API, CI/CD, événements, sans serveur).
- Questions **Flutter** (widgets, layout, état, performance, multi-plateforme).

Référence détaillée : [reference.md](reference.md).

---

## 1. Google Cloud Workflows

**Référence officielle** : [APIs and reference \| Workflows \| Google Cloud](https://docs.cloud.google.com/workflows/docs/apis)

- **Syntaxe** : steps, variables, conditions, boucles, sous-workflows, expressions (YAML/JSON).
- **Bibliothèque standard** : `sys.log`, `sys.sleep`, `http.get`/`post`, `json.encode`/`decode`, `text`, `math`, `retry`, `events.create_callback_endpoint` / `await_callback`.
- **Connecteurs** : `googleapis.firestore`, `googleapis.pubsub`, `googleapis.cloudfunctions`, `googleapis.storage`, etc. — appels type `connector.call_method`.
- **Exécutions** : Workflow Executions API — `run`, `cancel`, `get`, `list`; callbacks pour étapes asynchrones.
- **Bonnes pratiques** : idempotence des steps, retries avec backoff, gestion d’erreurs (try/except), éviter les timeouts (découper en sous-workflows si besoin).

Pour détails (syntaxe, paramètres des connecteurs, REST), voir [reference.md § Workflows](reference.md#workflows).

---

## 2. Développement d’applications Google Cloud

**Référence** : [Développement d’applications \| Google Cloud](https://docs.cloud.google.com/docs/application-development?hl=fr)

- **Gestion des API** : API Gateway, Apigee, Cloud Endpoints, clés API.
- **CI/CD** : Cloud Build, Artifact Registry, Cloud Deploy.
- **Événements / orchestration** : Cloud Scheduler, Cloud Tasks, Eventarc, **Workflows**, Pub/Sub.
- **Sans serveur** : Cloud Run, Cloud Functions.
- **Outils** : Cloud Code, Cloud Shell, Cloud Workstations, SDK gcloud.

Pour une app VTC : privilégier Eventarc/Workflows pour réactions événementielles, Cloud Run pour les services, Pub/Sub pour la messagerie asynchrone.

---

## 3. Google Maps Platform (niveau senior)

**Documentation** : [Documentation Google Maps Platform](https://developers.google.com/maps/documentation?hl=fr)

- **Cartes** : Maps JavaScript, SDK Android/iOS, **Google Maps pour Flutter** — clé API, restrictions (HTTP referrers, packages), facturation.
- **Routes** : API Routes (itinéraires, temps, distance), SDK Navigation (Android/iOS), Navigation pour Flutter.
- **Places** : API Places (Place Details, Search, Autocomplete), Geocoding / Geocoding inversé, Address Validation, Time Zone.
- **Sécurité** : pas de clé en dur côté client ; restrictions par clé ; signature numérique pour les appels sensibles ; bonnes pratiques OWASP.

En Flutter : utiliser le package officiel `google_maps_flutter` (+ `geolocator`, `geocoding` si besoin). Pour le web, charger le script Maps JS avec la clé et les restrictions appropriées.

Voir [reference.md § Maps](reference.md#maps).

---

## 4. Architecture type Uber / VTC

**Référence** : [uber-system-design – documentation](https://github.com/ericgitangu/uber-system-design/blob/main/documentation.md), [repo](https://github.com/ericgitangu/uber-system-design).

- **Couche client** : Web (React/Node), mobile (React Native / Flutter), temps réel (WebSocket).
- **Edge / gateway** : CDN, API Gateway (routage, rate limiting, versioning).
- **Microservices métier** : User, Driver, Trip, Payment, Location, Notification (et optionnel Pricing, Map).
- **Traitement événementiel** : Kafka ou Pub/Sub — événements de course, localisation, paiement ; event sourcing / CQRS si besoin.
- **Stockage** : transactionnel (PostgreSQL/Cloud SQL), séries temporelles / trajets (Cassandra ou Bigtable/Firestore selon volume), cache (Redis/Memorystore), documents (Firestore/MongoDB).
- **Infra** : orchestration (Kubernetes / GKE ou Cloud Run), IaC (Terraform), observabilité (Prometheus, tracing, logs).

Pour un projet type “Dreba Taxi VTC” : commencer par Firestore + Cloud Functions/Cloud Run + Flutter + Maps ; introduire Pub/Sub et Workflows dès que les flux asynchrones ou l’orchestration le justifient.

Voir [reference.md § Architecture VTC](reference.md#architecture-vtc).

---

## 5. Flutter (applications VTC / cartes)

**Documentation** : [Flutter documentation](https://docs.flutter.dev/), [API docs](https://api.flutter.dev).

- **Layout** : contraintes (down = constraints, up = size) ; `Widget` comme brique de base ; `MaterialApp`, `Scaffold`, `Column`/`Row`, `ListView`, `Stack`.
- **État** : `StatefulWidget`, `setState` ; pour des apps plus grandes : Provider, Riverpod, Bloc.
- **Maps** : `google_maps_flutter` — `GoogleMap`, `Marker`, `Polyline`, `CameraPosition` ; géolocalisation avec `geolocator` ; clé API configurée par plateforme (Android/iOS/Web).
- **Performance** : éviter les rebuilds inutiles (`const`, `RepaintBoundary`), listes longues avec `ListView.builder`, images avec `cached_network_image` si besoin.
- **Multi-plateforme** : vérifier les différences Android / iOS / Web (permissions, initialisation Maps, CORS sur le web).

Référence détaillée : [reference.md § Flutter](reference.md#flutter).

---

## Checklist rapide par domaine

**Workflows**  
- [ ] Steps et variables bien typés ; retries sur appels externes  
- [ ] Référence à la doc officielle pour la syntaxe exacte et les connecteurs

**Maps**  
- [ ] Clé API restreinte (referrers / packages) ; pas de clé en clair dans le repo  
- [ ] Utilisation des APIs adaptée (Routes pour itinéraires, Places pour adresses/POI)

**Architecture VTC**  
- [ ] Services découplés (Trip, Payment, Notification) ; événements pour cohérence éventuelle  
- [ ] Latence et cohérence prises en compte (cache, réplicas, idempotence)

**Flutter**  
- [ ] Clé Maps configurée pour chaque plateforme (Android manifest, iOS AppDelegate, web `index.html`)  
- [ ] Gestion des permissions (localisation) et états de chargement/erreur

---

## Liens officiels

| Domaine | Lien |
|--------|------|
| Workflows (APIs, syntaxe, connecteurs) | https://docs.cloud.google.com/workflows/docs/apis |
| Application development (FR) | https://docs.cloud.google.com/docs/application-development?hl=fr |
| Google Maps Platform (FR) | https://developers.google.com/maps/documentation?hl=fr |
| Flutter docs | https://docs.flutter.dev/ |
| Uber system design (ref.) | https://github.com/ericgitangu/uber-system-design |

Pour le détail des APIs, paramètres et exemples de code, consulter [reference.md](reference.md).
