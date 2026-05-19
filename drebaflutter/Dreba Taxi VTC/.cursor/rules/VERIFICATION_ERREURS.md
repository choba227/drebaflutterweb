# Règle : Vérification des erreurs après modifications

## 📋 Règle importante

**À chaque fois que je fais un changement conséquent sur ce projet, je dois :**

1. **Vérifier les erreurs de compilation** en exécutant :
   ```bash
   flutter analyze
   ```
   ou
   ```bash
   dart analyze [fichier_modifié]
   ```

2. **Tester la compilation** avec :
   ```bash
   flutter run
   ```

3. **Prévenir l'utilisateur** des types d'erreurs suivants qui peuvent survenir :

## ⚠️ Types d'erreurs courantes à vérifier

### 1. Erreurs de syntaxe
- **"Can't find '}' to match '{'"** : Accolades non fermées
- **"Can't find ')' to match '('"** : Parenthèses non fermées
- **"Expected ',' before this"** : Virgule manquante
- **"Expected ';' after this"** : Point-virgule manquant
- **"A function expression can't be named"** : Problème de structure de fonction

### 2. Erreurs de méthodes non définies
- **"The method 'X' isn't defined"** : Méthode manquante ou mal nommée
- **"Undefined name 'X'"** : Variable ou propriété non définie

### 3. Erreurs de types
- **"Too many positional arguments"** : Trop d'arguments passés
- **"Expected X but got Y"** : Type incorrect

### 4. Erreurs d'import
- **"Undefined class 'X'"** : Import manquant

## 🔍 Checklist de vérification

Avant de terminer une modification, vérifier :

- [ ] Aucune erreur de syntaxe (accolades, parenthèses, virgules)
- [ ] Toutes les méthodes appelées existent
- [ ] Toutes les variables utilisées sont définies
- [ ] Les imports sont corrects
- [ ] La compilation fonctionne (`flutter run` ou `dart analyze`)
- [ ] Les linters ne signalent pas d'erreurs critiques

## 📝 Exemple de message à l'utilisateur

Si des erreurs sont détectées, informer l'utilisateur ainsi :

```
⚠️ ATTENTION : Des erreurs ont été détectées après les modifications :

1. Erreurs de syntaxe dans [fichier] :
   - Ligne X: Can't find '}' to match '{'
   - Ligne Y: Expected ',' before this

2. Méthodes non définies :
   - '_buildHeader' n'est pas définie dans [fichier]

Ces erreurs ont été corrigées. Veuillez vérifier avec `flutter run`.
```

## 🎯 Application de la règle

Cette règle s'applique particulièrement lors de :
- Refactorisation de code
- Modification de structures de widgets complexes
- Ajout/suppression de méthodes
- Changements dans les fichiers de configuration
- Modifications touchant plusieurs fichiers
