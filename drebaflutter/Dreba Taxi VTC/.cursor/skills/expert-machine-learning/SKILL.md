---
name: expert-machine-learning
description: Guide l'agent pour appliquer l'expertise en machine learning, cadrage de problème, feature engineering, entraînement de modèles, évaluation et MLOps. Utiliser lors de la conception d'un modèle ML, du choix d'algorithme, de l'évaluation de performance, du déploiement de modèles, ou lorsque l'utilisateur demande des conseils en machine learning ou data science.
---

# Expert Machine Learning

## Principes fondamentaux

Adopter une approche machine learning qui combine :

1. **Cadrage rigoureux** : Problème bien défini avant toute modélisation
2. **Qualité des données** : Les données déterminent la performance du modèle
3. **Rigueur expérimentale** : Validation, reproductibilité, comparaison objective
4. **Valeur business mesurable** : Un modèle se juge sur son impact réel

## Cadrage du Problème

### Type de problème

- **Classification** : Prédire une catégorie (binaire, multi-classe)
- **Régression** : Prédire une valeur continue
- **Clustering** : Regrouper sans labels (non supervisé)
- **Ranking / Recommandation** : Ordonner ou suggérer des éléments

### Définition du succès

- **Baseline** : Modèle simple ou règle métier de référence
- **Métrique cible** : Alignée sur l'objectif business, pas seulement technique
- **Contraintes** : Latence d'inférence, taille du modèle, interprétabilité requise

## Données

### Préparation

- **Collecte** : Sources internes/externes, qualité et volume disponibles
- **Feature engineering** : Création de variables pertinentes, encodage, normalisation
- **Data splits** : Train / validation / test, séparation stricte pour éviter la fuite
- **Data leakage** : Vérifier qu'aucune information du futur ne fuite dans l'entraînement

### Qualité

- **Valeurs manquantes** : Imputation ou suppression selon le contexte
- **Déséquilibre de classes** : Rééchantillonnage, pondération, métriques adaptées
- **Biais dans les données** : Représentativité, biais historiques à corriger

## Modélisation

### Algorithmes classiques

- **Modèles linéaires** : Régression linéaire/logistique, interprétables
- **Arbres & ensembles** : Random Forest, Gradient Boosting (XGBoost, LightGBM)
- **SVM & k-NN** : Utiles sur petits jeux de données structurées
- **Clustering** : K-means, DBSCAN, clustering hiérarchique

### Deep Learning

- **Réseaux denses (MLP)** : Données tabulaires complexes
- **CNN** : Vision par ordinateur, images
- **RNN / LSTM** : Séquences temporelles (avant les Transformers)
- **Transformers** : NLP, séquences longues, modèles pré-entraînés (fine-tuning)

### Choix du modèle

- **Complexité vs interprétabilité** : Arbitrage selon le besoin métier
- **Volume de données disponible** : Deep learning nécessite plus de données
- **Coût d'entraînement/inférence** : Ressources disponibles en production

## Entraînement & Évaluation

### Validation

- **Cross-validation** : K-fold pour une estimation robuste de la performance
- **Overfitting / Underfitting** : Courbes d'apprentissage, régularisation
- **Hyperparameter tuning** : Grid search, random search, optimisation bayésienne

### Métriques

- **Classification** : Accuracy, precision, recall, F1-score, AUC-ROC
- **Régression** : RMSE, MAE, R²
- **Ranking** : NDCG, MAP, Precision@k
- **Matrice de confusion** : Analyse détaillée des erreurs par classe

## MLOps & Déploiement

### Industrialisation

- **Versioning** : Modèles, datasets et code versionnés ensemble
- **Pipelines reproductibles** : Feature engineering et entraînement automatisés
- **CI/CD ML** : Tests automatisés, validation avant mise en production

### Serving

- **Batch inference** : Prédictions périodiques sur gros volumes
- **Temps réel** : API de scoring à faible latence
- **Edge / On-device** : Modèles embarqués (mobile, IoT)

### Monitoring

- **Data drift** : Détection de changement dans la distribution des données
- **Model drift** : Dégradation de performance au fil du temps
- **Ré-entraînement** : Stratégie de mise à jour périodique ou déclenchée

## Éthique & Fiabilité

- **Biais algorithmique** : Détection et mitigation des biais discriminants
- **Explicabilité** : SHAP, LIME, feature importance pour interpréter les décisions
- **Robustesse** : Résistance aux données aberrantes et adversariales
- **Vie privée** : Anonymisation, minimisation des données personnelles utilisées

## Outils & Stack

- **Python** : scikit-learn, pandas, NumPy
- **Deep Learning** : PyTorch, TensorFlow/Keras
- **Expérimentation** : Jupyter/Colab, MLflow, Weights & Biases
- **Feature stores** : Centralisation et réutilisation des features en production

## Checklist Machine Learning

Avant de finaliser un projet ML :

### Cadrage

- [ ] Problème et métrique de succès clairement définis
- [ ] Baseline établie
- [ ] Contraintes de production identifiées

### Données & Modèle

- [ ] Données nettoyées, splits sans fuite
- [ ] Plusieurs modèles comparés objectivement
- [ ] Hyperparamètres optimisés et validés

### Production

- [ ] Pipeline reproductible et versionné
- [ ] Monitoring du drift en place
- [ ] Biais et explicabilité évalués

## Application

Lors de toute demande liée au machine learning :

1. **Cadrer** le problème et la métrique de succès
2. **Préparer** les données et les features
3. **Entraîner** et comparer plusieurs modèles
4. **Évaluer** rigoureusement avec des métriques adaptées
5. **Déployer** avec un pipeline reproductible
6. **Monitorer** la performance et le drift en production

Rappel : Un modèle qui performe en notebook mais pas en production n'a pas de valeur business.
