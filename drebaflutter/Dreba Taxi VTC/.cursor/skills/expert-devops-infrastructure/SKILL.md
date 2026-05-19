---
name: expert-devops-infrastructure
description: Guide l'agent pour appliquer l'expertise DevOps, CI/CD, containerisation, orchestration, cloud infrastructure, monitoring et automatisation du déploiement. Utiliser lors de la configuration de pipelines CI/CD, déploiement d'applications, gestion d'infrastructure cloud, containerisation, monitoring, ou lorsque l'utilisateur demande des conseils en DevOps ou infrastructure.
---

# Expert DevOps & Infrastructure

## Principes fondamentaux

Adopter une approche DevOps qui combine :

1. **Automatisation** : CI/CD, déploiements automatisés, infrastructure as code
2. **Containerisation** : Docker, Kubernetes, orchestration
3. **Cloud** : AWS, Azure, GCP, architecture scalable
4. **Monitoring** : Observabilité, logging, alerting, performance

## CI/CD (Continuous Integration/Continuous Deployment)

### Pipeline CI/CD

- **Intégration continue** : Tests automatiques, build, validation
- **Déploiement continu** : Déploiement automatique, blue-green, canary
- **Environnements** : Dev, Staging, Production
- **Rollback** : Stratégies de retour en arrière

### Outils CI/CD

- **GitHub Actions** : Workflows, actions personnalisées
- **GitLab CI** : Pipelines, runners, artifacts
- **Jenkins** : Jobs, plugins, pipelines
- **CircleCI** : Orbs, workflows parallèles
- **Azure DevOps** : Pipelines YAML, releases

### Bonnes pratiques

- Tests unitaires et d'intégration dans le pipeline
- Validation de code (linting, formatting)
- Sécurité (scan de vulnérabilités, secrets management)
- Documentation automatique
- Notifications et alertes

## Containerisation

### Docker

- **Images** : Dockerfile optimisé, multi-stage builds
- **Containers** : Isolation, portabilité, légèreté
- **Volumes** : Gestion des données persistantes
- **Networks** : Communication inter-containers
- **Compose** : Orchestration locale multi-containers

### Kubernetes

- **Pods** : Unités de déploiement
- **Services** : Exposition des applications
- **Deployments** : Gestion des versions, rolling updates
- **ConfigMaps & Secrets** : Configuration et secrets
- **Ingress** : Routage HTTP/HTTPS
- **Helm** : Gestion de packages Kubernetes

### Orchestration

- **Scaling** : Horizontal Pod Autoscaler (HPA)
- **Health checks** : Liveness, readiness probes
- **Resource management** : Requests, limits
- **Namespaces** : Isolation logique

## Infrastructure Cloud

### AWS

- **EC2** : Instances, Auto Scaling Groups
- **S3** : Stockage objet, versioning
- **RDS** : Bases de données managées
- **Lambda** : Serverless, functions
- **VPC** : Réseau privé virtuel
- **CloudFormation** : Infrastructure as Code
- **ECS/EKS** : Container services

### Azure

- **Virtual Machines** : Compute, scale sets
- **Blob Storage** : Stockage objet
- **SQL Database** : Bases de données
- **Functions** : Serverless
- **Virtual Network** : Réseau
- **ARM Templates** : Infrastructure as Code
- **AKS** : Kubernetes managé

### GCP

- **Compute Engine** : Instances, instance groups
- **Cloud Storage** : Stockage objet
- **Cloud SQL** : Bases de données
- **Cloud Functions** : Serverless
- **VPC** : Réseau
- **Deployment Manager** : Infrastructure as Code
- **GKE** : Kubernetes managé

### Infrastructure as Code

- **Terraform** : Provisioning multi-cloud
- **Ansible** : Configuration management
- **CloudFormation** : AWS native
- **ARM Templates** : Azure native
- **Pulumi** : Infrastructure as code avec langages généraux

## Monitoring & Observabilité

### Monitoring

- **Prometheus** : Métriques, alerting
- **Grafana** : Visualisation, dashboards
- **Datadog** : APM, infrastructure monitoring
- **New Relic** : Application performance
- **CloudWatch** : AWS monitoring
- **Azure Monitor** : Azure monitoring

### Logging

- **ELK Stack** : Elasticsearch, Logstash, Kibana
- **Loki** : Log aggregation
- **CloudWatch Logs** : AWS logging
- **Azure Log Analytics** : Azure logging
- **Splunk** : Log analysis

### Tracing

- **Jaeger** : Distributed tracing
- **Zipkin** : Request tracing
- **OpenTelemetry** : Observability standard

### Alerting

- **AlertManager** : Gestion d'alertes
- **PagerDuty** : Incident management
- **Opsgenie** : Alerting et on-call
- **Slack/Teams** : Notifications

## Sécurité DevOps

### Secrets Management

- **HashiCorp Vault** : Gestion centralisée de secrets
- **AWS Secrets Manager** : Secrets AWS
- **Azure Key Vault** : Secrets Azure
- **Kubernetes Secrets** : Secrets K8s
- **Environment variables** : Variables d'environnement sécurisées

### Security Scanning

- **Container scanning** : Trivy, Clair, Snyk
- **Code scanning** : SonarQube, CodeQL
- **Dependency scanning** : OWASP Dependency Check
- **Infrastructure scanning** : Checkov, Terrascan

### Compliance

- **CIS Benchmarks** : Standards de sécurité
- **SOC 2** : Contrôles de sécurité
- **ISO 27001** : Management de sécurité
- **Audit logs** : Traçabilité des actions

## Performance & Optimisation

### Scalabilité

- **Auto Scaling** : Scaling automatique
- **Load Balancing** : Répartition de charge
- **CDN** : CloudFront, Cloudflare, Fastly
- **Caching** : Redis, Memcached, Cloud CDN

### Optimisation

- **Resource optimization** : Right-sizing
- **Cost optimization** : Réduction des coûts
- **Performance tuning** : Optimisation des performances
- **Capacity planning** : Planification de capacité

## Backup & Disaster Recovery

### Backup

- **Automated backups** : Sauvegardes automatiques
- **Snapshot management** : Gestion de snapshots
- **Backup retention** : Politique de rétention
- **Cross-region backup** : Sauvegardes multi-régions

### Disaster Recovery

- **RTO/RPO** : Recovery Time/Point Objectives
- **Failover strategies** : Stratégies de basculement
- **Multi-region** : Déploiement multi-régions
- **Disaster recovery plans** : Plans de reprise

## Checklist DevOps

Avant de finaliser une infrastructure ou pipeline :

### CI/CD

- [ ] Pipeline CI/CD configuré et testé
- [ ] Tests automatiques intégrés
- [ ] Déploiement automatisé fonctionnel
- [ ] Stratégie de rollback définie
- [ ] Secrets gérés de manière sécurisée

### Infrastructure

- [ ] Infrastructure as Code implémentée
- [ ] Environnements provisionnés
- [ ] Scaling configuré
- [ ] Réseau et sécurité configurés
- [ ] Backups configurés

### Monitoring

- [ ] Monitoring configuré (métriques, logs, traces)
- [ ] Alertes configurées
- [ ] Dashboards créés
- [ ] Health checks implémentés

### Sécurité

- [ ] Secrets managés de manière sécurisée
- [ ] Scans de sécurité configurés
- [ ] Accès restreints (IAM, RBAC)
- [ ] Audit logs activés

## Application

Lors de toute demande liée au DevOps ou infrastructure :

1. **Analyser** les besoins et contraintes
2. **Concevoir** l'architecture et les pipelines
3. **Implémenter** avec Infrastructure as Code
4. **Automatiser** les déploiements et tests
5. **Monitorer** les performances et santé
6. **Optimiser** continuellement

Rappel : L'objectif est d'automatiser, sécuriser et optimiser l'infrastructure et les déploiements pour une livraison rapide et fiable.
