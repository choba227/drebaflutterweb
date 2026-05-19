# 🎨 Design, Pages et Structure - Améliorations Complètes

**Date : 10 Février 2026**

## 📋 Analyse de l'Architecture Actuelle

### Structure Actuelle
```
lib/
├── core/
│   ├── models/
│   ├── services/
│   ├── routing/
│   ├── theme/
│   └── widgets/
└── features/
    ├── client/
    │   └── presentation/
    │       ├── pages/
    │       └── widgets/
    ├── driver/
    │   └── presentation/
    │       ├── pages/
    │       └── widgets/
    └── reservation/
        └── presentation/
            ├── pages/
            └── widgets/
```

### Pages Actuelles

#### Client
- ✅ `client_dashboard_page.dart` (6 onglets : Accueil, Réservations, Historique, Favoris, Objets Perdus, Paramètres)
- ✅ `client_home_page.dart` (carte avec chauffeurs)
- ✅ `active_ride_page.dart` (suivi course)
- ✅ `favorites_page.dart`
- ✅ `client_profile_edit_page.dart`
- ✅ `client_recharge_page.dart`

#### Chauffeur
- ✅ `driver_dashboard_page.dart` (6 onglets : Accueil, Demandes, Historique, Stats, Carte, Profil)
- ✅ `driver_wallet_details_page.dart`
- ✅ `driver_recharge_page.dart`
- ✅ `driver_profile_edit_page.dart`
- ✅ `driver_settings_page.dart`

---

## 🎯 Recommandations de Design et Structure

### 1. **Architecture Modulaire Améliorée** ⭐⭐⭐⭐⭐

**Nouvelle Structure Proposée** :
```
lib/
├── core/
│   ├── models/
│   ├── services/
│   │   ├── matching_service.dart          # NOUVEAU : Service de matching intelligent
│   │   ├── driver_scoring_service.dart   # NOUVEAU : Calcul des scores
│   │   └── preferences_service.dart       # NOUVEAU : Gestion préférences
│   ├── routing/
│   ├── theme/
│   │   ├── app_theme.dart
│   │   ├── app_colors.dart                # NOUVEAU : Palette de couleurs unifiée
│   │   └── app_typography.dart            # NOUVEAU : Typographie cohérente
│   └── widgets/
│       ├── common/                        # NOUVEAU : Composants communs
│       │   ├── score_badge.dart
│       │   ├── distance_indicator.dart
│       │   ├── rating_stars.dart
│       │   └── surge_badge.dart
│       ├── client/                       # NOUVEAU : Composants client
│       │   ├── booking_card_enhanced.dart
│       │   ├── driver_match_preview.dart
│       │   └── waiting_status_card.dart
│       └── driver/                       # NOUVEAU : Composants chauffeur
│           ├── request_card_enhanced.dart
│           ├── match_score_indicator.dart
│           └── preferences_panel.dart
├── features/
│   ├── client/
│   │   └── presentation/
│   │       ├── pages/
│   │       │   ├── client_dashboard_page.dart      # AMÉLIORÉ
│   │       │   ├── client_home_page.dart           # AMÉLIORÉ
│   │       │   ├── active_ride_page.dart           # AMÉLIORÉ
│   │       │   ├── booking_details_page.dart      # NOUVEAU
│   │       │   └── driver_match_page.dart          # NOUVEAU : Page de matching
│   │       └── widgets/
│   │           ├── booking_list_tile.dart          # AMÉLIORÉ
│   │           ├── driver_card.dart                # AMÉLIORÉ
│   │           └── match_status_banner.dart        # NOUVEAU
│   ├── driver/
│   │   └── presentation/
│   │       ├── pages/
│   │       │   ├── driver_dashboard_page.dart      # AMÉLIORÉ
│   │       │   ├── requests_page.dart              # NOUVEAU : Page dédiée demandes
│   │       │   ├── preferences_page.dart           # NOUVEAU : Préférences chauffeur
│   │       │   ├── match_details_page.dart         # NOUVEAU : Détails matching
│   │       │   └── earnings_analytics_page.dart    # NOUVEAU : Analytics détaillés
│   │       └── widgets/
│   │           ├── request_card.dart                # AMÉLIORÉ
│   │           ├── score_display.dart               # NOUVEAU
│   │           └── preferences_widget.dart          # NOUVEAU
│   └── matching/                          # NOUVEAU : Feature dédiée matching
│       ├── presentation/
│       │   ├── pages/
│       │   │   ├── match_result_page.dart
│       │   │   └── batch_matching_status_page.dart
│       │   └── widgets/
│       │       ├── match_score_card.dart
│       │       ├── compatibility_indicator.dart
│       │       └── batch_timer_widget.dart
│       └── models/
│           ├── driver_match.dart
│           └── match_score.dart
```

---

## 🎨 Design System Unifié

### 1. **Palette de Couleurs Améliorée**

```dart
// lib/core/theme/app_colors.dart
class AppColors {
  // Couleurs principales (DREBA)
  static const Color primaryYellow = Color(0xFFFEC400);
  static const Color primaryOrange = Color(0xFFFF6B35);
  static const Color accentGold = Color(0xFFEDAE10);
  
  // Couleurs système
  static const Color success = Color(0xFF16A34A);
  static const Color error = Color(0xFFDC2626);
  static const Color warning = Color(0xFFF59E0B);
  static const Color info = Color(0xFF3B82F6);
  
  // Couleurs matching
  static const Color matchExcellent = Color(0xFF10B981);  // Vert (score > 0.8)
  static const Color matchGood = Color(0xFF3B82F6);       // Bleu (score 0.6-0.8)
  static const Color matchFair = Color(0xFFF59E0B);       // Orange (score 0.4-0.6)
  static const Color matchPoor = Color(0xFFEF4444);       // Rouge (score < 0.4)
  
  // Couleurs surge pricing
  static const Color surgeLow = Color(0xFF10B981);        // Prix normal
  static const Color surgeMedium = Color(0xFFF59E0B);    // +15-30%
  static const Color surgeHigh = Color(0xFFDC2626);       // +50%+
  
  // Couleurs statut
  static const Color statusPending = Color(0xFFF59E0B);
  static const Color statusAccepted = Color(0xFF3B82F6);
  static const Color statusInProgress = Color(0xFF8B5CF6);
  static const Color statusCompleted = Color(0xFF10B981);
  static const Color statusCancelled = Color(0xFFDC2626);
}
```

### 2. **Typographie Unifiée**

```dart
// lib/core/theme/app_typography.dart
class AppTypography {
  // Titres
  static TextStyle h1(BuildContext context) => GoogleFonts.inter(
    fontSize: 32,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.5,
  );
  
  static TextStyle h2(BuildContext context) => GoogleFonts.inter(
    fontSize: 24,
    fontWeight: FontWeight.w600,
    letterSpacing: -0.3,
  );
  
  static TextStyle h3(BuildContext context) => GoogleFonts.inter(
    fontSize: 20,
    fontWeight: FontWeight.w600,
  );
  
  // Corps de texte
  static TextStyle bodyLarge(BuildContext context) => GoogleFonts.inter(
    fontSize: 16,
    fontWeight: FontWeight.w400,
    height: 1.5,
  );
  
  static TextStyle bodyMedium(BuildContext context) => GoogleFonts.inter(
    fontSize: 14,
    fontWeight: FontWeight.w400,
    height: 1.5,
  );
  
  // Labels
  static TextStyle label(BuildContext context) => GoogleFonts.inter(
    fontSize: 12,
    fontWeight: FontWeight.w500,
    letterSpacing: 0.5,
  );
  
  // Captions
  static TextStyle caption(BuildContext context) => GoogleFonts.inter(
    fontSize: 11,
    fontWeight: FontWeight.w400,
    color: Colors.grey[600],
  );
}
```

---

## 📱 Pages Améliorées - Côté Client

### 1. **Client Dashboard - Structure Améliorée**

**Nouveaux Onglets** :
```
0. Accueil (Home)          → Carte + Actions rapides + Stats
1. Réservations (Bookings) → Liste avec filtres avancés
2. En Cours (Active)       → Course active (si applicable)
3. Historique (History)    → Historique avec analytics
4. Favoris (Favorites)     → Lieux favoris
5. Profil (Profile)        → Profil + Paramètres
```

**Améliorations** :

#### Onglet Accueil
```dart
// Nouveau design avec :
- Carte interactive avec chauffeurs disponibles (temps réel)
- Badge "Surge Pricing" si applicable
- Actions rapides : "Réserver", "Réserver pour plus tard"
- Statistiques rapides (Total courses, Taux de réussite, Temps moyen d'attente)
- Notifications de matching en temps réel
- Widget "Meilleurs chauffeurs" (basé sur historique)
```

#### Onglet Réservations
```dart
// Améliorations :
- Filtres avancés : Statut, Date, Type de service, Prix
- Recherche par adresse
- Tri : Plus récent, Plus proche, Prix croissant/décroissant
- Cards améliorées avec :
  * Score de matching (si chauffeur assigné)
  * Badge de statut coloré
  * Temps d'attente estimé
  * Indicateur de surge pricing
  * Actions rapides : Annuler, Contacter, Suivre
```

#### Nouvelle Page : Driver Match Page
```dart
// Page dédiée au matching
- Affichage des meilleurs chauffeurs disponibles
- Score de compatibilité pour chaque chauffeur
- Historique avec ce chauffeur (si applicable)
- Distance et temps d'arrivée estimé
- Note et nombre de courses
- Bouton "Choisir ce chauffeur" (priorité dans le matching)
```

---

### 2. **Active Ride Page - Améliorée**

**Nouvelles Fonctionnalités** :
```dart
// Améliorations :
- Carte 3D avec navigation (déjà présent)
- Widget "Match Score" : Score de compatibilité avec le chauffeur
- Widget "Driver Info" amélioré :
  * Photo, nom, note
  * Nombre de courses ensemble
  * Temps moyen d'arrivée (historique)
- Widget "Surge Pricing" : Affichage du multiplicateur
- Chat en temps réel avec le chauffeur
- Partage de position en temps réel
- Bouton "Urgence" (appel direct)
```

---

## 🚗 Pages Améliorées - Côté Chauffeur

### 1. **Driver Dashboard - Structure Améliorée**

**Nouveaux Onglets** :
```
0. Accueil (Home)          → Switch en ligne + Stats + Carte
1. Demandes (Requests)     → Liste des demandes avec scores
2. En Cours (Active)       → Course active (si applicable)
3. Historique (History)    → Historique avec filtres
4. Stats (Stats)          → Analytics détaillés
5. Profil (Profile)        → Profil + Préférences
```

**Améliorations** :

#### Onglet Accueil
```dart
// Nouveau design avec :
- Switch en ligne/hors ligne (grand et visible)
- Widget "Score de Performance" :
  * Score global
  * Note moyenne
  * Taux d'acceptation
  * Classement parmi les chauffeurs
- Statistiques rapides (6 cartes) :
  * Revenus aujourd'hui
  * Courses complétées
  * Temps moyen de réponse
  * Taux d'acceptation
  * Note moyenne
  * Classement
- Carte avec position en temps réel
- Widget "Préférences actives" : Zones, heures, types
```

#### Nouvelle Page : Requests Page (Dédiée)
```dart
// Page dédiée aux demandes avec matching intelligent
- Liste des demandes triées par score de matching
- Chaque card affiche :
  * Score de compatibilité (badge coloré)
  * Distance et temps d'arrivée
  * Prix (avec surge si applicable)
  * Type de service
  * Client info (si déjà travaillé ensemble)
  * Badge "Client favori" (si applicable)
  * Badge "Auto-accept" (si activé)
- Filtres :
  * Rayon (slider)
  * Type de service
  * Prix minimum/maximum
  * Score minimum
- Actions :
  * Accepter (avec confirmation)
  * Refuser (avec raison optionnelle)
  * Voir détails
- Timer pour batch matching (si applicable)
```

#### Nouvelle Page : Preferences Page
```dart
// Page de configuration des préférences
- Zones préférées :
  * Carte interactive pour sélectionner zones
  * Liste des zones sauvegardées
  * Rayon par zone
- Heures préférées :
  * Sélecteur d'heures (slider ou checkboxes)
  * Jours de la semaine
- Types de service :
  * Checkboxes pour chaque type
- Auto-accept :
  * Liste des clients favoris
  * Toggle pour activer/désactiver
- Distance maximale :
  * Slider pour définir le rayon max
- Notifications :
  * Sons activés/désactivés
  * Vibrations activées/désactivées
  * Mode silencieux (heures)
```

#### Nouvelle Page : Match Details Page
```dart
// Page de détails d'une demande avec scoring
- Header avec score de matching (grand et visible)
- Détails de la demande :
  * Adresse départ/destination
  * Distance totale
  * Prix estimé
  * Type de service
- Détails du client :
  * Nom (si disponible)
  * Note moyenne (si disponible)
  * Nombre de courses (si disponible)
  * Historique ensemble (si applicable)
- Pourquoi ce matching :
  * Liste des facteurs de score
  * Distance : +X points
  * Historique : +X points
  * Note : +X points
  * etc.
- Actions :
  * Accepter
  * Refuser
  * Voir sur carte
```

---

## 🧩 Composants Réutilisables

### 1. **Score Badge Widget**

```dart
// lib/core/widgets/common/score_badge.dart
class ScoreBadge extends StatelessWidget {
  final double score; // 0.0 - 1.0
  final String? label;
  
  const ScoreBadge({
    required this.score,
    this.label,
  });
  
  @override
  Widget build(BuildContext context) {
    Color color;
    String text;
    
    if (score >= 0.8) {
      color = AppColors.matchExcellent;
      text = 'Excellent';
    } else if (score >= 0.6) {
      color = AppColors.matchGood;
      text = 'Bon';
    } else if (score >= 0.4) {
      color = AppColors.matchFair;
      text = 'Moyen';
    } else {
      color = AppColors.matchPoor;
      text = 'Faible';
    }
    
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color, width: 1.5),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
            ),
          ),
          SizedBox(width: 6),
          Text(
            label ?? text,
            style: AppTypography.label(context).copyWith(
              color: color,
              fontWeight: FontWeight.w600,
            ),
          ),
          SizedBox(width: 4),
          Text(
            '${(score * 100).toInt()}%',
            style: AppTypography.label(context).copyWith(
              color: color,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}
```

### 2. **Enhanced Request Card**

```dart
// lib/core/widgets/driver/enhanced_request_card.dart
class EnhancedRequestCard extends StatelessWidget {
  final Booking booking;
  final double? matchScore;
  final double? distance;
  final VoidCallback? onAccept;
  final VoidCallback? onReject;
  final VoidCallback? onDetails;
  
  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: InkWell(
        onTap: onDetails,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header avec score
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          booking.pickupAddress ?? 'Adresse inconnue',
                          style: AppTypography.h3(context),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        SizedBox(height: 4),
                        if (distance != null)
                          Row(
                            children: [
                              Icon(Icons.location_on, size: 14, color: Colors.grey[600]),
                              SizedBox(width: 4),
                              Text(
                                '${distance!.toStringAsFixed(1)} km',
                                style: AppTypography.caption(context),
                              ),
                            ],
                          ),
                      ],
                    ),
                  ),
                  if (matchScore != null)
                    ScoreBadge(score: matchScore!),
                ],
              ),
              
              SizedBox(height: 12),
              
              // Prix avec surge
              Row(
                children: [
                  Text(
                    '${booking.estimatedPrice?.toStringAsFixed(0) ?? '0'} FCFA',
                    style: AppTypography.h2(context).copyWith(
                      color: AppTheme.primaryOrange,
                    ),
                  ),
                  if (booking.surgeMultiplier != null && booking.surgeMultiplier! > 1.0)
                    SurgeBadge(multiplier: booking.surgeMultiplier!),
                ],
              ),
              
              SizedBox(height: 12),
              
              // Type de service
              Container(
                padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: _getServiceTypeColor(booking.serviceType).withOpacity(0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  _getServiceTypeLabel(booking.serviceType),
                  style: AppTypography.label(context).copyWith(
                    color: _getServiceTypeColor(booking.serviceType),
                  ),
                ),
              ),
              
              SizedBox(height: 16),
              
              // Actions
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: onReject,
                      icon: Icon(Icons.close, size: 18),
                      label: Text('Refuser'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.error,
                        side: BorderSide(color: AppColors.error),
                      ),
                    ),
                  ),
                  SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: ElevatedButton.icon(
                      onPressed: onAccept,
                      icon: Icon(Icons.check, size: 18),
                      label: Text('Accepter'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.success,
                        foregroundColor: Colors.white,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
```

### 3. **Surge Badge Widget**

```dart
// lib/core/widgets/common/surge_badge.dart
class SurgeBadge extends StatelessWidget {
  final double multiplier;
  
  @override
  Widget build(BuildContext context) {
    Color color;
    if (multiplier >= 1.5) {
      color = AppColors.surgeHigh;
    } else if (multiplier >= 1.15) {
      color = AppColors.surgeMedium;
    } else {
      color = AppColors.surgeLow;
    }
    
    return Container(
      margin: EdgeInsets.only(left: 8),
      padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color, width: 1),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.local_fire_department, size: 14, color: color),
          SizedBox(width: 4),
          Text(
            '${((multiplier - 1) * 100).toInt()}%',
            style: AppTypography.label(context).copyWith(
              color: color,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
```

---

## 🔄 Flux Utilisateur Améliorés

### 1. **Flux Client - Réservation avec Matching**

```
1. Client crée réservation
   ↓
2. Page "Recherche de chauffeur"
   - Animation de recherche
   - Affichage du batch matching en cours
   - Timer (30 secondes)
   ↓
3a. Chauffeur accepte (< 30s)
   → Page "Chauffeur trouvé"
   - Photo et nom du chauffeur
   - Score de matching
   - Distance et temps d'arrivée
   - Bouton "Suivre la course"
   ↓
3b. Aucun chauffeur (< 30s)
   → Élargissement automatique du rayon
   → Nouveau batch matching (15s)
   ↓
4. Page "Course active"
   - Carte avec position en temps réel
   - Chat avec chauffeur
   - Score de matching affiché
   - Statut de la course
```

### 2. **Flux Chauffeur - Réception de Demande**

```
1. Notification push reçue
   ↓
2. Page "Demandes" mise à jour
   - Nouvelle demande apparaît en haut
   - Score de matching affiché
   - Badge "Nouveau" (animation)
   ↓
3. Chauffeur clique sur la demande
   → Page "Détails de la demande"
   - Score de matching détaillé
   - Pourquoi ce matching (facteurs)
   - Détails complets
   - Actions : Accepter / Refuser
   ↓
4a. Accepte
   → Transaction Firestore
   → Redirection vers "Course active"
   → Navigation 3D (si activée)
   ↓
4b. Refuse
   → Retour à la liste
   → Demande disparaît pour ce chauffeur
```

---

## 📐 Structure de Pages Détaillée

### **Client Dashboard - Structure Complète**

```dart
class ClientDashboardPage extends StatefulWidget {
  // 6 onglets avec IndexedStack pour performance
}

// Onglet 0 : Accueil
class _ClientHomeTab extends StatelessWidget {
  // - Carte interactive (Google Maps)
  // - Widget "Actions rapides" (floating)
  // - Widget "Statistiques rapides" (4 cartes)
  // - Widget "Meilleurs chauffeurs" (carousel horizontal)
  // - Widget "Notifications" (matching, promotions)
}

// Onglet 1 : Réservations
class _ClientBookingsTab extends StatelessWidget {
  // - Filtres (Chips)
  // - Recherche (SearchBar)
  // - Liste de BookingCardEnhanced
  // - Pull-to-refresh
  // - Empty state
}

// Onglet 2 : En Cours
class _ClientActiveTab extends StatelessWidget {
  // - Si course active : ActiveRidePage intégrée
  // - Sinon : Empty state avec CTA "Réserver"
}

// Onglet 3 : Historique
class _ClientHistoryTab extends StatelessWidget {
  // - Filtres temporels (Aujourd'hui, Semaine, Mois, Tout)
  // - Groupement par date
  // - Liste de BookingHistoryCard
  // - Analytics (graphiques)
}

// Onglet 4 : Favoris
class _ClientFavoritesTab extends StatelessWidget {
  // - Liste de lieux favoris
  // - Carte pour visualiser
  // - Actions : Réserver, Supprimer, Modifier
}

// Onglet 5 : Profil
class _ClientProfileTab extends StatelessWidget {
  // - Photo de profil
  // - Informations personnelles
  // - Paramètres
  // - Statistiques personnelles
  // - Déconnexion
}
```

### **Driver Dashboard - Structure Complète**

```dart
class DriverDashboardPage extends StatefulWidget {
  // 6 onglets avec IndexedStack
}

// Onglet 0 : Accueil
class _DriverHomeTab extends StatelessWidget {
  // - Switch en ligne/hors ligne (grand)
  // - Widget "Score de Performance"
  // - Statistiques rapides (6 cartes)
  // - Carte avec position
  // - Widget "Préférences actives"
}

// Onglet 1 : Demandes
class _DriverRequestsTab extends StatelessWidget {
  // - Filtres (rayon, type, prix, score)
  // - Liste de EnhancedRequestCard
  // - Tri par score (par défaut)
  // - Pull-to-refresh
  // - Empty state
}

// Onglet 2 : En Cours
class _DriverActiveTab extends StatelessWidget {
  // - Si course active : Course active intégrée
  // - Sinon : Empty state
}

// Onglet 3 : Historique
class _DriverHistoryTab extends StatelessWidget {
  // - Filtres temporels
  // - Groupement par date
  // - Liste de RideHistoryCard
  // - Analytics détaillés
}

// Onglet 4 : Stats
class _DriverStatsTab extends StatelessWidget {
  // - Graphiques (revenus, courses)
  // - Métriques détaillées
  // - Comparaison avec autres chauffeurs
  // - Tendances
}

// Onglet 5 : Profil
class _DriverProfileTab extends StatelessWidget {
  // - Photo de profil
  // - Informations personnelles
  // - Informations véhicule
  // - Score de performance détaillé
  // - Préférences (lien vers page dédiée)
  // - Paramètres
}
```

---

## 🎨 Design Patterns Recommandés

### 1. **Material Design 3 (Material You)**

- Utiliser les composants Material 3
- Système de couleurs dynamiques
- Animations fluides et naturelles
- Élévation et ombres subtiles

### 2. **Glassmorphism (pour certains éléments)**

```dart
// Pour les cards flottantes
class GlassCard extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.8),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.1),
            blurRadius: 20,
            offset: Offset(0, 10),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
          child: child,
        ),
      ),
    );
  }
}
```

### 3. **Micro-interactions**

- Haptic feedback sur toutes les actions importantes
- Animations de transition fluides
- Feedback visuel immédiat
- Loading states élégants

### 4. **Empty States Élégants**

```dart
class EmptyStateWidget extends StatelessWidget {
  final String title;
  final String message;
  final IconData icon;
  final VoidCallback? action;
  final String? actionLabel;
  
  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: Colors.grey[100],
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 48, color: Colors.grey[400]),
          ),
          SizedBox(height: 24),
          Text(title, style: AppTypography.h3(context)),
          SizedBox(height: 8),
          Text(message, style: AppTypography.bodyMedium(context)),
          if (action != null) ...[
            SizedBox(height: 24),
            ElevatedButton.icon(
              onPressed: action,
              icon: Icon(Icons.add),
              label: Text(actionLabel ?? 'Commencer'),
            ),
          ],
        ],
      ),
    );
  }
}
```

---

## 📊 Composants de Données Visuelles

### 1. **Graphiques et Analytics**

```dart
// Utiliser fl_chart pour les graphiques
// - Graphique de revenus (ligne)
// - Graphique de courses (barres)
// - Graphique de performance (radar)
// - Graphique de tendances (sparklines)
```

### 2. **Indicateurs de Performance**

```dart
class PerformanceIndicator extends StatelessWidget {
  final String label;
  final double value;
  final double maxValue;
  final Color color;
  
  @override
  Widget build(BuildContext context) {
    final percentage = (value / maxValue).clamp(0, 1);
    
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(label, style: AppTypography.label(context)),
            Text(
              '${(percentage * 100).toInt()}%',
              style: AppTypography.label(context).copyWith(
                fontWeight: FontWeight.w700,
                color: color,
              ),
            ),
          ],
        ),
        SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: percentage,
            backgroundColor: Colors.grey[200],
            valueColor: AlwaysStoppedAnimation<Color>(color),
            minHeight: 8,
          ),
        ),
      ],
    );
  }
}
```

---

## 🚀 Implémentation Progressive

### Phase 1 : Fondations (Semaine 1-2)
1. ✅ Créer le design system (couleurs, typographie)
2. ✅ Créer les composants communs de base
3. ✅ Améliorer les pages existantes avec le nouveau design

### Phase 2 : Matching (Semaine 3-4)
1. ✅ Créer les composants de matching (score badge, etc.)
2. ✅ Créer la page Requests dédiée pour chauffeur
3. ✅ Intégrer le scoring dans les cards existantes

### Phase 3 : Préférences (Semaine 5-6)
1. ✅ Créer la page Preferences pour chauffeur
2. ✅ Intégrer les préférences dans le matching
3. ✅ Créer les widgets de configuration

### Phase 4 : Analytics (Semaine 7-8)
1. ✅ Créer les pages d'analytics
2. ✅ Intégrer les graphiques
3. ✅ Créer les indicateurs de performance

---

## ✅ Checklist de Vérification

### Design
- [ ] Design system unifié créé
- [ ] Palette de couleurs cohérente
- [ ] Typographie cohérente
- [ ] Composants réutilisables créés
- [ ] Animations fluides
- [ ] Haptic feedback partout

### Structure
- [ ] Architecture modulaire respectée
- [ ] Pages organisées logiquement
- [ ] Navigation intuitive
- [ ] Empty states élégants
- [ ] Loading states cohérents

### Fonctionnalités
- [ ] Matching intelligent intégré
- [ ] Scoring visible partout
- [ ] Préférences fonctionnelles
- [ ] Analytics complets
- [ ] Notifications intelligentes

---

## 🎯 Résultat Attendu

Une application Flutter moderne, élégante et fonctionnelle qui :

1. **Offre une expérience utilisateur exceptionnelle** (client et chauffeur)
2. **Intègre toutes les améliorations de matching** de manière transparente
3. **Utilise un design system cohérent** et professionnel
4. **Performance optimale** avec animations fluides
5. **Accessibilité** pour tous les utilisateurs

**Style visuel** : Moderne, épuré, inspiré d'Uber/Lyft mais avec l'identité DREBA.
