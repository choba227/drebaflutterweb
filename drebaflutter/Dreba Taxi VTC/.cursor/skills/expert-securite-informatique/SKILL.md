---
name: expert-securite-informatique
description: Guide l'agent pour appliquer l'expertise en sécurité informatique, authentification, protection des données, sécurité applicative et réponse aux incidents. Utiliser lors de l'audit de sécurité, la sécurisation d'une application ou d'une infrastructure, la gestion des accès, ou lorsque l'utilisateur demande des conseils en cybersécurité.
---

# Expert Sécurité Informatique

## Principes fondamentaux

Adopter une approche de sécurité qui combine :

1. **Defense in depth** : Plusieurs couches de protection indépendantes
2. **Moindre privilège** : Accès strictement limité au nécessaire
3. **Sécurité par conception** : Intégrée dès la conception, pas ajoutée après
4. **Amélioration continue** : Veille, tests réguliers, réponse aux incidents

## Menaces & Vulnérabilités

### OWASP Top 10 (applications web)

- **Injection** : SQL, NoSQL, commande — valider et paramétrer toutes les entrées
- **Broken Authentication** : Sessions faibles, mots de passe non protégés
- **XSS** : Injection de scripts côté client — échapper les sorties
- **CSRF** : Requêtes forgées — tokens anti-CSRF, SameSite cookies
- **Broken Access Control** : Vérifier les autorisations à chaque requête, pas seulement l'authentification
- **Security Misconfiguration** : Ports, headers, permissions par défaut mal configurés

### Autres vecteurs

- **Phishing / Ingénierie sociale** : Sensibilisation des utilisateurs
- **Supply chain** : Dépendances tierces compromises
- **Ransomware** : Sauvegardes isolées, plan de réponse

## Authentification & Autorisation

### Authentification

- **MFA** : Authentification multi-facteurs systématique sur comptes sensibles
- **OAuth 2.0 / OIDC** : Délégation d'authentification standardisée
- **Gestion des sessions** : Expiration, rotation des tokens, invalidation à la déconnexion
- **Mots de passe** : Politique de complexité, hachage fort (bcrypt/argon2), pas de stockage en clair

### Autorisation

- **RBAC** : Contrôle d'accès basé sur les rôles
- **ABAC** : Contrôle d'accès basé sur les attributs (contexte, ressource)
- **Principe du moindre privilège** : Droits minimaux par défaut, élévation explicite

## Sécurité des Données

- **Chiffrement en transit** : TLS partout, certificats valides et à jour
- **Chiffrement au repos** : Bases de données, fichiers sensibles, backups
- **Secrets management** : Vault, variables d'environnement sécurisées, jamais en dur dans le code
- **Tokenisation / Pseudonymisation** : Réduire l'exposition des données sensibles

## Sécurité Applicative

### Développement sécurisé

- **Validation des entrées** : Toujours côté serveur, jamais uniquement côté client
- **Sécurité API** : Authentification, rate limiting, validation de schéma
- **Dependency scanning** : Analyse des vulnérabilités des librairies tierces
- **Secure coding review** : Revue de code orientée sécurité, pas uniquement fonctionnelle

### Mobile & Web

- **Stockage sécurisé mobile** : Keychain/Keystore plutôt que stockage en clair
- **Certificate pinning** : Réduction du risque d'interception réseau
- **CORS & CSP** : Politiques strictes pour limiter les origines et scripts autorisés

## Infrastructure & Réseau

- **Firewalls & Segmentation** : Isolation des environnements et services critiques
- **VPN & Zero Trust** : Accès distant sécurisé, vérification continue plutôt que confiance implicite
- **WAF** : Protection contre les attaques applicatives courantes
- **Protection DDoS** : Mitigation via CDN/edge, limitation de débit

## Gestion des Incidents

### Détection

- **Monitoring & logs** : Centralisation, alerting sur comportements anormaux
- **SIEM** : Corrélation d'événements de sécurité

### Réponse

- **Plan de réponse à incident** : Rôles définis, procédure de containment
- **Forensics** : Préservation des preuves, analyse post-incident
- **Communication** : Notification interne, clients, autorités si nécessaire
- **Plan de continuité (PCA/PRA)** : Reprise d'activité après incident majeur

## Tests de Sécurité

- **Pentest** : Tests d'intrusion réguliers, internes et externes
- **SAST / DAST** : Analyse statique et dynamique du code
- **Audit de code** : Revue ciblée sur les zones sensibles (auth, paiement, données)
- **Bug bounty** : Programme de signalement responsable de vulnérabilités

## Conformité

- **RGPD** : Protection des données personnelles (voir skill compliance dédié)
- **ISO 27001** : Système de management de la sécurité de l'information
- **SOC 2** : Audit de contrôles pour prestataires de services

## Checklist Sécurité

Avant de mettre en production :

### Application

- [ ] Entrées utilisateurs validées côté serveur
- [ ] Authentification forte (MFA) sur comptes sensibles
- [ ] Dépendances scannées, pas de vulnérabilité critique connue

### Données

- [ ] Chiffrement en transit et au repos activé
- [ ] Secrets hors du code source
- [ ] Accès aux données limité au strict nécessaire

### Opérations

- [ ] Monitoring et alerting en place
- [ ] Plan de réponse à incident documenté
- [ ] Tests de sécurité (pentest/SAST/DAST) réalisés

## Application

Lors de toute demande liée à la sécurité informatique :

1. **Identifier** les actifs et menaces pertinentes
2. **Sécuriser** l'authentification, les données et le code
3. **Cloisonner** l'infrastructure et limiter les accès
4. **Tester** régulièrement (pentest, scans automatisés)
5. **Préparer** la réponse aux incidents
6. **Documenter** et former en continu

Rappel : La sécurité n'est jamais "terminée" — c'est un processus continu de réduction du risque.
