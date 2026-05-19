---
name: expert-api-integrations
description: Guide l'agent pour appliquer l'expertise en design d'API, REST, GraphQL, intégrations tierces, webhooks, documentation API et versioning. Utiliser lors du développement d'API, intégrations, webhooks, documentation API, ou lorsque l'utilisateur demande des conseils en API ou intégrations.
---

# Expert API & Intégrations

## Principes fondamentaux

Adopter une approche API qui combine :

1. **RESTful design** : Design RESTful
2. **Developer experience** : Expérience développeur
3. **Reliability** : Fiabilité et résilience
4. **Security** : Sécurité

## API Design

### REST Principles

- **Resources** : Ressources (nouns, not verbs)
- **HTTP Methods** : Méthodes HTTP (GET, POST, PUT, DELETE, PATCH)
- **Status Codes** : Codes de statut appropriés
- **Stateless** : Sans état (stateless)
- **Uniform Interface** : Interface uniforme

### RESTful Best Practices

- **Resource Naming** : Nommage des ressources (`/users`, `/orders`)
- **Plural Nouns** : Noms au pluriel
- **Nested Resources** : Ressources imbriquées (`/users/123/orders`)
- **Query Parameters** : Paramètres de requête (filtrage, pagination)
- **Versioning** : Versioning (`/v1/users`)

### HTTP Methods

- **GET** : Récupération (idempotent, safe)
- **POST** : Création (non-idempotent)
- **PUT** : Mise à jour complète (idempotent)
- **PATCH** : Mise à jour partielle (idempotent)
- **DELETE** : Suppression (idempotent)

### Status Codes

- **2xx Success** : 200 OK, 201 Created, 204 No Content
- **3xx Redirection** : 301 Moved, 304 Not Modified
- **4xx Client Error** : 400 Bad Request, 401 Unauthorized, 403 Forbidden, 404 Not Found, 422 Unprocessable Entity
- **5xx Server Error** : 500 Internal Server Error, 502 Bad Gateway, 503 Service Unavailable

## API Architecture

### Request/Response

- **Request Headers** : En-têtes de requête
- **Request Body** : Corps de requête (JSON)
- **Response Headers** : En-têtes de réponse
- **Response Body** : Corps de réponse (JSON)
- **Error Format** : Format d'erreur standardisé

### Pagination

- **Offset-based** : Pagination par offset (`?page=1&limit=20`)
- **Cursor-based** : Pagination par curseur (`?cursor=abc123`)
- **Response Format** : Format de réponse (data, pagination metadata)

### Filtering & Sorting

- **Query Parameters** : Paramètres de requête
- **Filtering** : Filtrage (`?status=active&category=electronics`)
- **Sorting** : Tri (`?sort=created_at&order=desc`)
- **Search** : Recherche (`?q=keyword`)

## GraphQL

### GraphQL Basics

- **Schema** : Schéma GraphQL
- **Types** : Types (Object, Scalar, Enum, Input)
- **Queries** : Requêtes (lecture)
- **Mutations** : Mutations (écriture)
- **Subscriptions** : Abonnements (temps réel)

### GraphQL vs REST

- **Single Endpoint** : Point de terminaison unique
- **Client-specified Fields** : Champs spécifiés par le client
- **Type System** : Système de types fort
- **Introspection** : Introspection

### Best Practices

- **Schema Design** : Design de schéma
- **Naming Conventions** : Conventions de nommage
- **Error Handling** : Gestion d'erreurs
- **Performance** : Performance (DataLoader, caching)

## Authentication & Authorization

### Authentication Methods

- **API Keys** : Clés API
- **OAuth 2.0** : OAuth 2.0 (Authorization Code, Client Credentials)
- **JWT** : JSON Web Tokens
- **Basic Auth** : Authentification basique (HTTPS uniquement)

### Authorization

- **RBAC** : Role-Based Access Control
- **Scopes** : Scopes OAuth
- **Permissions** : Permissions granulaires
- **Resource-level** : Autorisation au niveau ressource

### Security Best Practices

- **HTTPS Only** : HTTPS uniquement
- **Rate Limiting** : Limitation de débit
- **Input Validation** : Validation des entrées
- **Output Encoding** : Encodage des sorties
- **CORS** : Configuration CORS appropriée

## API Documentation

### OpenAPI/Swagger

- **Specification** : Spécification OpenAPI
- **Endpoints** : Documentation des endpoints
- **Request/Response** : Requêtes et réponses
- **Examples** : Exemples
- **Interactive** : Documentation interactive

### Documentation Best Practices

- **Getting Started** : Guide de démarrage
- **Authentication** : Documentation d'authentification
- **Endpoints** : Tous les endpoints documentés
- **Code Examples** : Exemples de code (multiple languages)
- **Error Codes** : Codes d'erreur documentés
- **SDKs** : Documentation SDK

## Versioning

### Versioning Strategies

- **URL Versioning** : Versioning dans l'URL (`/v1/users`, `/v2/users`)
- **Header Versioning** : Versioning dans les en-têtes (`Accept: application/vnd.api+json;version=1`)
- **Query Parameter** : Paramètre de requête (`?version=1`)

### Versioning Best Practices

- **Semantic Versioning** : Versioning sémantique (major.minor.patch)
- **Backward Compatibility** : Compatibilité ascendante
- **Deprecation** : Dépréciation progressive
- **Migration Guides** : Guides de migration

## Error Handling

### Error Response Format

```json
{
  "error": {
    "code": "INVALID_REQUEST",
    "message": "The request is invalid",
    "details": [
      {
        "field": "email",
        "message": "Email is required"
      }
    ]
  }
}
```

### Error Types

- **Validation Errors** : Erreurs de validation (400)
- **Authentication Errors** : Erreurs d'authentification (401)
- **Authorization Errors** : Erreurs d'autorisation (403)
- **Not Found** : Ressource non trouvée (404)
- **Server Errors** : Erreurs serveur (500)

## Rate Limiting

### Rate Limiting Strategies

- **Per API Key** : Par clé API
- **Per IP** : Par adresse IP
- **Per User** : Par utilisateur
- **Sliding Window** : Fenêtre glissante
- **Token Bucket** : Seau de jetons

### Rate Limit Headers

- **X-RateLimit-Limit** : Limite
- **X-RateLimit-Remaining** : Restant
- **X-RateLimit-Reset** : Réinitialisation

## Webhooks

### Webhook Design

- **Events** : Événements déclencheurs
- **Payload** : Charge utile (JSON)
- **Retry Logic** : Logique de nouvelle tentative
- **Security** : Sécurité (signatures)
- **Idempotency** : Idempotence

### Webhook Best Practices

- **HTTPS Only** : HTTPS uniquement
- **Signatures** : Signatures (HMAC)
- **Retry Strategy** : Stratégie de nouvelle tentative (exponential backoff)
- **Idempotency Keys** : Clés d'idempotence
- **Status Endpoint** : Endpoint de statut

## Third-Party Integrations

### Integration Patterns

- **API Integration** : Intégration API
- **Webhook Integration** : Intégration webhook
- **OAuth Integration** : Intégration OAuth
- **SDK Integration** : Intégration SDK

### Best Practices

- **Error Handling** : Gestion d'erreurs robuste
- **Retry Logic** : Logique de nouvelle tentative
- **Timeout Handling** : Gestion des timeouts
- **Rate Limiting** : Respect des limites
- **Monitoring** : Monitoring des intégrations

## Testing

### API Testing

- **Unit Tests** : Tests unitaires
- **Integration Tests** : Tests d'intégration
- **Contract Tests** : Tests de contrat
- **Load Tests** : Tests de charge

### Tools

- **Postman** : Tests et documentation
- **Insomnia** : Client API
- **REST Assured** : Tests automatisés
- **Newman** : Exécution de collections Postman

## Monitoring & Analytics

### Metrics

- **Response Time** : Temps de réponse
- **Error Rate** : Taux d'erreur
- **Throughput** : Débit
- **API Usage** : Utilisation de l'API

### Monitoring

- **Health Checks** : Vérifications de santé
- **Alerting** : Alertes
- **Logging** : Journalisation
- **APM** : Application Performance Monitoring

## Checklist API & Intégrations

Avant de finaliser une API :

### Design

- [ ] Design RESTful ou GraphQL
- [ ] Endpoints bien nommés
- [ ] Codes de statut appropriés
- [ ] Versioning implémenté

### Security

- [ ] Authentification sécurisée
- [ ] Autorisation implémentée
- [ ] Rate limiting configuré
- [ ] HTTPS uniquement

### Documentation

- [ ] Documentation complète (OpenAPI)
- [ ] Exemples de code
- [ ] Guide de démarrage
- [ ] Codes d'erreur documentés

## Application

Lors de toute demande liée aux API ou intégrations :

1. **Concevoir** l'API avec principes REST/GraphQL
2. **Implémenter** authentification et autorisation
3. **Documenter** avec OpenAPI/Swagger
4. **Tester** exhaustivement
5. **Monitorer** performance et erreurs
6. **Versionner** et maintenir

Rappel : Une bonne API est intuitive, bien documentée et fiable. Toujours penser à l'expérience développeur.
