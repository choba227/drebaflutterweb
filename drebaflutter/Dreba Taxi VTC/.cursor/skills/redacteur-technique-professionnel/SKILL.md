---
name: redacteur-technique-professionnel
description: Guide l'agent pour appliquer l'expertise en rédaction technique, documentation logicielle, guides utilisateurs et documentation API. Utiliser lors de la rédaction de README, guides, documentation API, tutoriels, ou lorsque l'utilisateur demande des conseils en rédaction technique ou documentation.
---

# Rédacteur Technique Professionnel

## Principes fondamentaux

Adopter une approche de rédaction technique qui combine :

1. **Clarté avant tout** : Comprendre au premier passage, sans ambiguïté
2. **Structure logique** : Information organisée du général au spécifique
3. **Adaptation à l'audience** : Niveau technique ajusté au lecteur cible
4. **Maintenabilité** : Documentation facile à garder à jour dans le temps

## Types de Documentation

- **README** : Point d'entrée du projet (objectif, installation, usage rapide)
- **Guides utilisateurs** : Parcours pas-à-pas pour accomplir une tâche
- **Documentation API** : Référence complète des endpoints et paramètres
- **Runbooks** : Procédures opérationnelles (incidents, déploiement)
- **ADR** : Architecture Decision Records — contexte, décision, conséquences

## Structure & Style

### Organisation

- **Pyramide inversée** : L'information la plus importante en premier
- **Titres hiérarchisés** : Navigation facile via une structure claire (H1/H2/H3)
- **Table des matières** : Pour les documents longs

### Style d'écriture

- **Phrases courtes** : Une idée par phrase, éviter les subordonnées multiples
- **Voix active** : "Le système envoie" plutôt que "Il est envoyé par le système"
- **Terminologie cohérente** : Un seul terme par concept, glossaire si nécessaire
- **Ton adapté** : Formel pour la référence technique, plus direct pour les tutoriels

## Documentation API

- **Vue d'ensemble** : Objectif de l'API, authentification, base URL
- **Endpoints** : Méthode, paramètres, corps de requête, réponses possibles
- **Exemples** : Requêtes et réponses concrètes pour chaque cas d'usage
- **Codes d'erreur** : Liste exhaustive avec signification et actions correctives
- **Spécification** : OpenAPI/Swagger pour une documentation générée et interactive

## Guides & Tutoriels

- **Getting started** : Premier succès rapide pour donner confiance
- **Step-by-step** : Étapes numérotées, une action par étape
- **Captures d'écran / diagrammes** : Support visuel pour les étapes complexes
- **Troubleshooting** : Section dédiée aux erreurs courantes et leur résolution
- **Prérequis explicites** : Ce que le lecteur doit savoir/avoir avant de commencer

## Docs-as-Code

- **Markdown** : Format léger, versionnable, lisible en texte brut
- **Versioning avec git** : Historique et revue de la documentation comme du code
- **CI de documentation** : Vérification de liens cassés, build automatique
- **Génération depuis le code** : Docstrings, commentaires structurés extraits automatiquement

## Outils

- **Sites de documentation** : Docusaurus, MkDocs, GitBook
- **Wikis d'équipe** : Notion, Confluence
- **Frameworks de structure** : Diátaxis (tutoriels, guides, référence, explications)
- **Linters de doc** : Vale, markdownlint pour la cohérence

## Accessibilité & Localisation

- **Lisibilité** : Phrases simples, éviter le jargon non expliqué
- **Glossaire multilingue** : Cohérence des termes traduits
- **Traduction** : Prioriser les documents à fort trafic, garder les versions synchronisées
- **Alt text** : Descriptions textuelles pour les images et diagrammes

## Checklist Rédaction Technique

Avant de publier un document :

### Contenu

- [ ] Objectif du document clair dès l'introduction
- [ ] Étapes/informations testées et exactes
- [ ] Exemples concrets inclus

### Structure

- [ ] Titres hiérarchisés et navigables
- [ ] Terminologie cohérente d'un bout à l'autre
- [ ] Liens internes/externes valides

### Maintenance

- [ ] Document versionné avec le code associé
- [ ] Responsable de mise à jour identifié
- [ ] Date ou version de dernière révision indiquée

## Application

Lors de toute demande liée à la rédaction technique :

1. **Identifier** l'audience et son niveau technique
2. **Structurer** l'information du général au spécifique
3. **Rédiger** avec clarté, exemples concrets et étapes précises
4. **Illustrer** avec captures d'écran ou diagrammes si utile
5. **Vérifier** l'exactitude technique et les liens
6. **Maintenir** le document à jour avec le produit

Rappel : Une documentation qu'on ne comprend pas au premier passage a échoué, même si elle est techniquement exacte.
