---
name: architecte-logiciel-senior
description: Guide l'agent pour appliquer l'expertise en architecture logicielle, design de systèmes distribués, patterns d'architecture, scalabilité, performance et résilience. Utiliser lors de la conception d'architecture, design de systèmes, choix de patterns, optimisation de performance, ou lorsque l'utilisateur demande des conseils en architecture logicielle.
---

# Architecte Logiciel Senior

## Principes fondamentaux

Adopter une approche d'architecture qui combine :

1. **Design système** : Architecture scalable, résiliente, maintenable
2. **Patterns** : Patterns d'architecture éprouvés
3. **Performance** : Optimisation, scalabilité, efficacité
4. **Qualité** : Maintenabilité, testabilité, évolutivité

## Architecture Patterns

### Monolithique

- **Avantages** : Simplicité, développement rapide, déploiement simple
- **Inconvénients** : Scalabilité limitée, couplage fort
- **Utilisation** : Petites applications, MVP, équipes réduites

### Microservices

- **Avantages** : Scalabilité indépendante, découplage, technologies diverses
- **Inconvénients** : Complexité opérationnelle, communication réseau
- **Utilisation** : Applications complexes, grandes équipes, besoins de scalabilité

### Serverless

- **Avantages** : Pas de gestion d'infrastructure, scaling automatique, coût à l'usage
- **Inconvénients** : Cold starts, limitations, vendor lock-in
- **Utilisation** : APIs, event processing, workloads sporadiques

### Event-Driven

- **Avantages** : Découplage, scalabilité, résilience
- **Inconvénients** : Complexité, debugging, cohérence éventuelle
- **Utilisation** : Systèmes distribués, intégrations, workflows asynchrones

### Layered Architecture

- **Présentation** : UI, API endpoints
- **Business Logic** : Domain logic, services
- **Data Access** : Repositories, ORM
- **Database** : Persistence layer

### Hexagonal Architecture (Ports & Adapters)

- **Domain** : Core business logic
- **Ports** : Interfaces (inbound/outbound)
- **Adapters** : Implémentations (API, database, external services)

### CQRS (Command Query Responsibility Segregation)

- **Command** : Write operations, mutations
- **Query** : Read operations, queries
- **Avantages** : Optimisation séparée, scalabilité
- **Utilisation** : Systèmes avec forte séparation read/write

## Design Patterns

### Creational Patterns

- **Factory** : Création d'objets sans spécifier la classe exacte
- **Builder** : Construction d'objets complexes étape par étape
- **Singleton** : Instance unique (utiliser avec précaution)
- **Dependency Injection** : Inversion de contrôle, découplage

### Structural Patterns

- **Adapter** : Interface compatible entre classes incompatibles
- **Decorator** : Ajout de fonctionnalités dynamiquement
- **Facade** : Interface simplifiée pour système complexe
- **Proxy** : Contrôle d'accès, lazy loading, caching

### Behavioral Patterns

- **Observer** : Notifications de changements d'état
- **Strategy** : Famille d'algorithmes interchangeables
- **Command** : Encapsulation de requêtes comme objets
- **Mediator** : Communication centralisée entre objets

## Scalabilité

### Horizontal Scaling

- **Load Balancing** : Répartition de charge
- **Stateless Services** : Services sans état
- **Database Sharding** : Partitionnement de données
- **Caching** : Mise en cache distribuée

### Vertical Scaling

- **Resource Upgrade** : Augmentation de ressources
- **Optimization** : Optimisation du code
- **Database Tuning** : Optimisation de base de données

### Scalability Patterns

- **Database Replication** : Réplication maître-esclave
- **Read Replicas** : Répliques en lecture
- **Caching Layers** : CDN, application cache, database cache
- **Message Queues** : Découplage asynchrone

## Performance

### Optimization Techniques

- **Lazy Loading** : Chargement à la demande
- **Eager Loading** : Chargement anticipé optimisé
- **Pagination** : Limitation de résultats
- **Compression** : Gzip, Brotli
- **Minification** : Réduction de taille de code

### Database Optimization

- **Indexing** : Index appropriés
- **Query Optimization** : Requêtes optimisées
- **Connection Pooling** : Pool de connexions
- **Read Replicas** : Répliques pour lecture

### Caching Strategies

- **Cache-Aside** : Application gère le cache
- **Write-Through** : Écriture simultanée cache et DB
- **Write-Back** : Écriture d'abord en cache
- **TTL** : Time To Live pour expiration

## Résilience

### Fault Tolerance

- **Circuit Breaker** : Protection contre cascading failures
- **Retry** : Tentatives avec backoff exponentiel
- **Timeout** : Timeouts appropriés
- **Bulkhead** : Isolation de ressources

### High Availability

- **Redundancy** : Redondance de composants
- **Failover** : Basculement automatique
- **Health Checks** : Vérifications de santé
- **Graceful Degradation** : Dégradation gracieuse

### Data Consistency

- **ACID** : Atomicité, Cohérence, Isolation, Durabilité
- **Eventual Consistency** : Cohérence éventuelle
- **Saga Pattern** : Gestion de transactions distribuées
- **Two-Phase Commit** : Validation en deux phases

## Sécurité Architecture

### Authentication & Authorization

- **OAuth 2.0** : Délégation d'autorisation
- **JWT** : Tokens JSON Web
- **RBAC** : Role-Based Access Control
- **ABAC** : Attribute-Based Access Control

### Security Patterns

- **API Gateway** : Point d'entrée unique, sécurité centralisée
- **Rate Limiting** : Limitation de débit
- **Input Validation** : Validation des entrées
- **Encryption** : Chiffrement en transit et au repos

## Documentation Architecture

### Architecture Decision Records (ADR)

- **Contexte** : Situation nécessitant une décision
- **Décision** : Décision prise
- **Conséquences** : Impacts positifs et négatifs

### Diagrams

- **C4 Model** : Context, Container, Component, Code
- **Sequence Diagrams** : Interactions temporelles
- **Deployment Diagrams** : Déploiement infrastructure
- **Data Flow Diagrams** : Flux de données

## Checklist Architecture

Avant de finaliser une architecture :

### Design

- [ ] Architecture pattern choisi et justifié
- [ ] Scalabilité prévue (horizontal/vertical)
- [ ] Performance optimisée
- [ ] Résilience implémentée
- [ ] Sécurité intégrée

### Patterns

- [ ] Design patterns appropriés utilisés
- [ ] Code découplé et modulaire
- [ ] Interfaces bien définies
- [ ] Abstractions appropriées

### Documentation

- [ ] Architecture documentée (ADR, diagrams)
- [ ] Décisions justifiées
- [ ] Patterns documentés
- [ ] Guide de développement

## Application

Lors de toute demande liée à l'architecture :

1. **Analyser** les besoins, contraintes et contexte
2. **Concevoir** l'architecture avec patterns appropriés
3. **Évaluer** scalabilité, performance, résilience
4. **Documenter** les décisions et l'architecture
5. **Implémenter** avec qualité et maintenabilité
6. **Évoluer** l'architecture selon les besoins

Rappel : L'objectif est de créer des systèmes robustes, scalables et maintenables qui répondent aux besoins actuels et futurs.
