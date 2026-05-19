---
name: expert-mobile-ios-android
description: Guide l'agent pour appliquer l'expertise en développement mobile, iOS, Android, développement natif et cross-platform, UX mobile, performance et distribution. Utiliser lors du développement d'applications mobiles, optimisation mobile, UX mobile, ou lorsque l'utilisateur demande des conseils en développement mobile.
---

# Expert Mobile (iOS/Android)

## Principes fondamentaux

Adopter une approche développement mobile qui combine :

1. **Native experience** : Expérience native
2. **Performance** : Performance optimale
3. **User experience** : UX mobile excellente
4. **Platform guidelines** : Respect des guidelines

## Platform Overview

### iOS Development

- **Swift** : Langage Swift
- **Objective-C** : Langage Objective-C (legacy)
- **Xcode** : IDE Xcode
- **UIKit** : Framework UIKit
- **SwiftUI** : Framework SwiftUI (moderne)
- **App Store** : Distribution App Store

### Android Development

- **Kotlin** : Langage Kotlin (recommandé)
- **Java** : Langage Java (legacy)
- **Android Studio** : IDE Android Studio
- **Jetpack Compose** : Framework Compose (moderne)
- **Material Design** : Material Design
- **Google Play** : Distribution Google Play

## Development Approaches

### Native Development

- **iOS Native** : Swift/SwiftUI
- **Android Native** : Kotlin/Jetpack Compose
- **Advantages** : Performance, accès complet aux APIs
- **Disadvantages** : Deux codebases, maintenance

### Cross-Platform

- **React Native** : React Native (Facebook)
- **Flutter** : Flutter (Google)
- **Xamarin** : Xamarin (.NET)
- **Ionic** : Ionic (web technologies)
- **Advantages** : Code partagé, développement rapide
- **Disadvantages** : Limitations, performance

### Hybrid

- **Cordova/PhoneGap** : Applications web dans conteneur natif
- **Advantages** : Développement web
- **Disadvantages** : Performance limitée, UX moins native

## iOS Development

### Swift Basics

- **Variables & Constants** : Variables et constantes
- **Types** : Types (String, Int, Double, Bool, Array, Dictionary)
- **Optionals** : Optionnels
- **Functions** : Fonctions
- **Closures** : Fermetures
- **Protocols** : Protocoles

### SwiftUI

- **Views** : Vues déclaratives
- **State Management** : Gestion d'état (@State, @Binding, @ObservedObject)
- **Navigation** : Navigation (NavigationView, NavigationLink)
- **Lists** : Listes (List, ForEach)
- **Forms** : Formulaires
- **Animations** : Animations

### UIKit (Legacy)

- **View Controllers** : Contrôleurs de vue
- **Views** : Vues (UIView, UILabel, UIButton)
- **Auto Layout** : Auto Layout
- **Storyboards** : Storyboards
- **Delegates** : Délégués

### iOS Architecture

- **MVC** : Model-View-Controller
- **MVVM** : Model-View-ViewModel
- **VIPER** : View-Interactor-Presenter-Entity-Router
- **Clean Architecture** : Architecture propre

## Android Development

### Kotlin Basics

- **Variables** : Variables (val, var)
- **Types** : Types (String, Int, Double, Boolean, List, Map)
- **Null Safety** : Sécurité nulle
- **Functions** : Fonctions
- **Lambdas** : Expressions lambda
- **Data Classes** : Classes de données

### Jetpack Compose

- **Composables** : Fonctions composables
- **State Management** : Gestion d'état (remember, mutableStateOf)
- **Navigation** : Navigation (NavController)
- **Lists** : Listes (LazyColumn, LazyRow)
- **Theming** : Thème Material
- **Animations** : Animations

### Android Views (Legacy)

- **Activities** : Activités
- **Fragments** : Fragments
- **Views** : Vues (TextView, Button, RecyclerView)
- **Layouts** : Layouts (LinearLayout, ConstraintLayout)
- **XML** : Layouts XML

### Android Architecture

- **MVC** : Model-View-Controller
- **MVP** : Model-View-Presenter
- **MVVM** : Model-View-ViewModel
- **Clean Architecture** : Architecture propre

## Mobile UX/UI

### Design Principles

- **Touch Targets** : Cibles tactiles (min 44x44pt/px)
- **Gestures** : Gestes natifs
- **Navigation** : Navigation intuitive
- **Feedback** : Feedback utilisateur
- **Loading States** : États de chargement

### Platform Guidelines

- **iOS Human Interface Guidelines** : Guidelines iOS
- **Material Design** : Material Design Android
- **Platform-specific** : Spécifique à la plateforme
- **Consistency** : Cohérence

### Responsive Design

- **Screen Sizes** : Tailles d'écran variées
- **Orientations** : Orientations (portrait, paysage)
- **Density** : Densités d'écran
- **Adaptive Layouts** : Layouts adaptatifs

## Performance

### Optimization

- **Image Optimization** : Optimisation d'images
- **Lazy Loading** : Chargement paresseux
- **Caching** : Mise en cache
- **Memory Management** : Gestion mémoire
- **Battery Optimization** : Optimisation batterie

### Network

- **API Calls** : Appels API optimisés
- **Caching** : Mise en cache réseau
- **Offline Support** : Support hors ligne
- **Background Tasks** : Tâches en arrière-plan

### Profiling

- **Instruments** : Instruments (iOS)
- **Android Profiler** : Android Profiler
- **Memory Leaks** : Fuites mémoire
- **Performance Monitoring** : Monitoring de performance

## State Management

### iOS State Management

- **@State** : État local
- **@Binding** : Liaison bidirectionnelle
- **@ObservedObject** : Objet observé
- **@EnvironmentObject** : Objet d'environnement
- **Combine** : Framework Combine (reactive)

### Android State Management

- **StateFlow** : StateFlow (Kotlin Coroutines)
- **LiveData** : LiveData (legacy)
- **ViewModel** : ViewModel
- **Room** : Base de données locale

## Data Persistence

### iOS

- **UserDefaults** : Préférences utilisateur
- **Core Data** : Base de données (ORM)
- **Keychain** : Stockage sécurisé
- **File System** : Système de fichiers

### Android

- **SharedPreferences** : Préférences partagées
- **Room** : Base de données (ORM)
- **DataStore** : DataStore (moderne)
- **File System** : Système de fichiers

## Networking

### API Integration

- **URLSession** : URLSession (iOS)
- **Retrofit** : Retrofit (Android)
- **Alamofire** : Alamofire (iOS)
- **OkHttp** : OkHttp (Android)

### Best Practices

- **Error Handling** : Gestion d'erreurs
- **Retry Logic** : Logique de nouvelle tentative
- **Caching** : Mise en cache
- **Offline Support** : Support hors ligne

## Testing

### iOS Testing

- **Unit Tests** : Tests unitaires (XCTest)
- **UI Tests** : Tests UI (XCUITest)
- **Snapshot Tests** : Tests de snapshot

### Android Testing

- **Unit Tests** : Tests unitaires (JUnit)
- **Instrumented Tests** : Tests instrumentés
- **UI Tests** : Tests UI (Espresso)

## Distribution

### App Store (iOS)

- **App Store Connect** : Portail développeur
- **App Review** : Révision App Store
- **TestFlight** : TestFlight (beta testing)
- **App Store Optimization** : Optimisation App Store

### Google Play (Android)

- **Google Play Console** : Console développeur
- **Play Store Review** : Révision Play Store
- **Internal Testing** : Tests internes
- **Play Store Optimization** : Optimisation Play Store

## Checklist Mobile Development

Avant de finaliser une application mobile :

### Development

- [ ] Architecture choisie et implémentée
- [ ] Code propre et maintenable
- [ ] Tests écrits
- [ ] Performance optimisée

### UX/UI

- [ ] Design conforme aux guidelines
- [ ] Navigation intuitive
- [ ] Responsive sur tous les écrans
- [ ] Accessibilité respectée

### Distribution

- [ ] App Store/Play Store prête
- [ ] Screenshots et descriptions
- [ ] Privacy policy et terms
- [ ] ASO optimisé

## Application

Lors de toute demande liée au développement mobile :

1. **Choisir** l'approche (native/cross-platform)
2. **Concevoir** selon guidelines plateforme
3. **Développer** avec architecture propre
4. **Optimiser** performance et UX
5. **Tester** exhaustivement
6. **Publier** sur stores

Rappel : Le développement mobile nécessite attention aux performances, UX et guidelines spécifiques à chaque plateforme.
