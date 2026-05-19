# Référence détaillée – Cloud, Maps, VTC, Flutter

Ce fichier complète le skill **senior-cloud-maps-flutter-vtc**. Pour une vue d’ensemble et les déclencheurs, voir [SKILL.md](SKILL.md).

---

## Workflows

**Source** : [APIs and reference \| Workflows \| Google Cloud](https://docs.cloud.google.com/workflows/docs/apis)

### Syntaxe (résumé)

- **Steps** : séquence nommée ; `assign` pour les variables, `call` pour sous-workflow ou connecteur.
- **Variables** : typage implicite (string, int, list, map) ; accès par `variable_name` ou `map.key`.
- **Conditions** : `switch` / `conditions` avec branches et `next` pour sauter des steps.
- **Itération** : `for` avec `range` ou liste ; `continue` / `break` selon la syntaxe supportée.
- **Erreurs** : `try` / `except` ; `raise` pour remonter ; retries via `retry` (predicate, backoff).

### Bibliothèque standard (principaux)

| Module | Exemples | Usage |
|--------|----------|--------|
| `sys` | `sys.log`, `sys.now`, `sys.sleep` | Logs, timestamps, pause |
| `http` | `http.get`, `http.post`, `http.request` | Appels HTTP avec retries par défaut |
| `json` | `json.encode`, `json.decode`, `json.encode_to_string` | Sérialisation |
| `text` | `text.split`, `text.replace_all`, `text.to_lower` | Chaînes |
| `math` | `math.min`, `math.max`, `math.floor` | Numérique |
| `retry` | `retry.default_retry`, `retry.always` | Politique de retry |
| `events` | `events.create_callback_endpoint`, `events.await_callback` | Callbacks asynchrones |

### Connecteurs googleapis (exemples)

- **Firestore** : `googleapis.firestore.v1.projects.databases.documents.get` / `create` / `patch` / `delete` / `runQuery`.
- **Pub/Sub** : `googleapis.pubsub.v1.projects.topics.publish`, `subscriptions.pull`.
- **Cloud Functions** : `googleapis.cloudfunctions.v1.projects.locations.functions.call`.
- **Storage** : `googleapis.storage.v1.objects.get` / `insert` / `delete`.

Format typique dans un step :  
`call: googleapis.connector_name.api.version.resource.method`  
avec `args:` (body, queryParams, etc.) selon l’API.

### Workflow Executions API (REST)

- **Créer/lancer** : `POST .../workflows/{id}/executions` (body avec `argument` JSON).
- **Consulter** : `GET .../executions/{executionId}` ; états (ACTIVE, SUCCEEDED, FAILED, etc.).
- **Annuler** : `POST .../executions/{executionId}:cancel`.
- **Callbacks** : `sendHttpCallback` pour notifier une URL depuis une étape en attente.

### Bonnes pratiques

- Rendre les steps idempotents quand ils modifient l’état (ex. écriture Firestore avec id explicite).
- Utiliser des timeouts et des retries adaptés aux APIs externes.
- Découper les workflows longs en sous-workflows pour éviter les timeouts d’exécution.

---

## Application development (Google Cloud)

**Source** : [Développement d’applications \| Google Cloud](https://docs.cloud.google.com/docs/application-development?hl=fr)

### Produits par cas d’usage

- **Gestion des API** : API Gateway, API Keys, Apigee, Cloud Endpoints.
- **CI/CD** : Cloud Build, Artifact Registry, Cloud Deploy, Container Registry (legacy).
- **Applications événementielles** : Cloud Scheduler, Cloud Tasks, Eventarc, Workflows, Pub/Sub, Pub/Sub Lite.
- **Sans serveur** : Cloud Run, Cloud Functions (v1/v2), App Engine.
- **Outils** : Cloud Code (VS Code, IntelliJ), Cloud Shell, Cloud Workstations, SDK gcloud.

Pour une app VTC : combiner Cloud Run (microservices), Pub/Sub (événements course/notification), Workflows (orchestration multi-étapes), Eventarc (réaction à des événements GCP/Firestore).

---

## Maps

**Source** : [Documentation Google Maps Platform](https://developers.google.com/maps/documentation?hl=fr)

### Produits principaux

- **Cartes** : API Maps JavaScript, SDK Android/iOS, **Google Maps pour Flutter**, API Maps Embed, Static, Map Tiles.
- **Routes** : API Routes (itinéraires, durée, distance), SDK Navigation (Android/iOS), Navigation Flutter, API Roads, Route Optimization.
- **Lieux** : API Places (Place Details, Search, Autocomplete), Geocoding / inverse, Address Validation, Time Zone, Places Aggregate.
- **Environnement** : Air Quality, Pollen, Solar, Weather (selon besoin).

### Sécurité et facturation

- Ne jamais exposer une clé API sans restrictions.
- Restreindre par HTTP referrers (web), par nom de package (Android), par identifiant de bundle (iOS).
- Utiliser la signature numérique pour les requêtes sensibles (serveur ou proxy signant).
- Consulter la facturation et les quotas dans Google Cloud Console.

### Flutter

- Package **google_maps_flutter** : `GoogleMap`, `Marker`, `Polyline`, `Circle`, `CameraPosition` ; contrôle de la caméra, types de carte.
- Clé API : Android (`AndroidManifest.xml` / manifest placeholders), iOS (`AppDelegate`), Web (script dans `index.html` avec clé).
- Géolocalisation : `geolocator` ; demander les permissions (Android permissions, iOS `Info.plist`).
- Geocoding : package `geocoding` ou appels à l’API Geocoding depuis un backend pour ne pas exposer la clé.

---

## Architecture VTC

**Source** : [uber-system-design – documentation](https://github.com/ericgitangu/uber-system-design/blob/main/documentation.md), [repo](https://github.com/ericgitangu/uber-system-design).

### Couches

1. **Clients** : Web (React/Node, GraphQL), mobile (React Native / Flutter), WebSocket pour temps réel.
2. **Edge** : CDN, Load Balancer, API Gateway (routage, rate limit, versioning).
3. **Sécurité** : Auth (JWT/OAuth), RBAC, secrets (Vault ou Secret Manager), chiffrement.
4. **Microservices** : User, Driver, Trip, Payment, Location, Notification (Pricing, Map si besoin).
5. **Streaming / événements** : Kafka ou **Pub/Sub** — événements de course, position, paiement.
6. **Stockage** : SQL pour transactionnel (users, payments), NoSQL/séries temporelles pour trajets/historique, cache (Redis/Memorystore), objets (Storage).
7. **Infra** : Kubernetes/GKE ou Cloud Run, Terraform, monitoring (Prometheus, traces, logs).

### Services métier typiques

- **User** : inscription, profil, préférences.
- **Driver** : onboarding, documents, disponibilité, métriques.
- **Trip** : cycle de vie (demande, matching, début, fin), ETA, tarification, historique.
- **Payment** : moyens de paiement, traitement, remboursements, fraude.
- **Location** : GPS temps réel, géofencing, historique de position.
- **Notification** : push, SMS, email, in-app.

### Principes

- Découplage par événements (Pub/Sub) pour cohérence éventuelle et scalabilité.
- Cache (Memorystore/Redis) pour sessions et données chaudes (ex. positions).
- Idempotence des opérations critiques (paiements, création de course).
- Observabilité : métriques métier (courses/min, taux de succès paiement), traces, alertes.

---

## Flutter

**Source** : [Flutter documentation](https://docs.flutter.dev/), [API docs](https://api.flutter.dev).

### Layout et widgets

- Contraintes : “Constraints go down, sizes go up, parent sets position.”
- Widgets de base : `Container`, `Column`, `Row`, `Stack`, `ListView`, `GridView`, `Expanded`, `Flexible`.
- Material : `MaterialApp`, `Scaffold`, `AppBar`, `FloatingActionButton`, `Drawer`, `BottomNavigationBar`.

### État

- Local : `StatefulWidget` + `setState`.
- Partagé / global : Provider, Riverpod, Bloc (ou équivalents) selon la taille de l’app.

### Maps (Flutter)

- `GoogleMap` : `initialCameraPosition`, `markers`, `polylines`, `onMapCreated`, `mapType`.
- Mise à jour de la caméra : `GoogleMapController.animateCamera` / `moveCamera`.
- Clé API : configurer par plateforme (voir section Maps ci-dessus).

### Performance

- Utiliser `const` partout où c’est possible.
- Listes longues : `ListView.builder` (lazy).
- Images réseau : `cached_network_image` pour le cache.
- Éviter les rebuilds inutiles (splitting widgets, `const`, `RepaintBoundary`).

### Multi-plateforme

- Android : permissions dans `AndroidManifest.xml` ; clé Maps dans le manifest.
- iOS : `Info.plist` (localisation, etc.) ; clé Maps dans `AppDelegate`.
- Web : CORS, chargement du script Maps dans `index.html`, clé avec restrictions referrer.

---

Pour les URLs et versions exactes des APIs, toujours vérifier la documentation officielle liée dans [SKILL.md](SKILL.md).
