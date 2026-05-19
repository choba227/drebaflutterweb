# 🧩 Exemples de Composants Améliorés

**Date : 10 Février 2026**

Ce document contient des exemples de code concrets pour implémenter les améliorations de design et structure.

---

## 1. Score Badge Widget

```dart
// lib/core/widgets/common/score_badge.dart
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_typography.dart';

class ScoreBadge extends StatelessWidget {
  final double score; // 0.0 - 1.0
  final String? label;
  final bool showPercentage;
  
  const ScoreBadge({
    super.key,
    required this.score,
    this.label,
    this.showPercentage = true,
  });
  
  Color get _color {
    if (score >= 0.8) return AppColors.matchExcellent;
    if (score >= 0.6) return AppColors.matchGood;
    if (score >= 0.4) return AppColors.matchFair;
    return AppColors.matchPoor;
  }
  
  String get _text {
    if (score >= 0.8) return label ?? 'Excellent';
    if (score >= 0.6) return label ?? 'Bon';
    if (score >= 0.4) return label ?? 'Moyen';
    return label ?? 'Faible';
  }
  
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: _color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _color, width: 1.5),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              color: _color,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 6),
          Text(
            _text,
            style: AppTypography.label(context).copyWith(
              color: _color,
              fontWeight: FontWeight.w600,
            ),
          ),
          if (showPercentage) ...[
            const SizedBox(width: 4),
            Text(
              '${(score * 100).toInt()}%',
              style: AppTypography.label(context).copyWith(
                color: _color,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
```

---

## 2. Enhanced Request Card (Chauffeur)

```dart
// lib/core/widgets/driver/enhanced_request_card.dart
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import '../../../core/models/booking_model.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_typography.dart';
import '../../common/score_badge.dart';
import '../../common/surge_badge.dart';

class EnhancedRequestCard extends StatelessWidget {
  final Booking booking;
  final double? matchScore;
  final double? distanceKm;
  final int? estimatedMinutes;
  final VoidCallback? onAccept;
  final VoidCallback? onReject;
  final VoidCallback? onDetails;
  final bool isNew;
  
  const EnhancedRequestCard({
    super.key,
    required this.booking,
    this.matchScore,
    this.distanceKm,
    this.estimatedMinutes,
    this.onAccept,
    this.onReject,
    this.onDetails,
    this.isNew = false,
  });
  
  Color _getServiceTypeColor(String? type) {
    switch (type?.toUpperCase()) {
      case 'VIP':
        return AppTheme.accentGold;
      case 'STANDARD':
        return AppTheme.primaryOrange;
      default:
        return AppTheme.primaryGreen;
    }
  }
  
  String _getServiceTypeLabel(String? type) {
    switch (type?.toUpperCase()) {
      case 'VIP':
        return 'Taxi VIP';
      case 'STANDARD':
        return 'Taxi Standard';
      default:
        return 'Taxi Simple';
    }
  }
  
  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      elevation: isNew ? 4 : 2,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: isNew
            ? BorderSide(color: AppColors.info, width: 2)
            : BorderSide.none,
      ),
      child: InkWell(
        onTap: onDetails,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header avec score et badge "Nouveau"
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (isNew)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            decoration: BoxDecoration(
                              color: AppColors.info.withOpacity(0.1),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.circle, size: 8, color: AppColors.info),
                                const SizedBox(width: 4),
                                Text(
                                  'Nouveau',
                                  style: AppTypography.label(context).copyWith(
                                    color: AppColors.info,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        if (isNew) const SizedBox(height: 8),
                        Text(
                          booking.pickupAddress ?? 'Adresse inconnue',
                          style: AppTypography.h3(context),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 4),
                        if (booking.destinationAddress != null)
                          Text(
                            '→ ${booking.destinationAddress}',
                            style: AppTypography.bodyMedium(context).copyWith(
                              color: Colors.grey[600],
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                      ],
                    ),
                  ),
                  if (matchScore != null)
                    ScoreBadge(score: matchScore!),
                ],
              ),
              
              const SizedBox(height: 12),
              
              // Informations de distance et temps
              if (distanceKm != null || estimatedMinutes != null)
                Row(
                  children: [
                    if (distanceKm != null) ...[
                      Icon(Icons.location_on, size: 16, color: Colors.grey[600]),
                      const SizedBox(width: 4),
                      Text(
                        '${distanceKm!.toStringAsFixed(1)} km',
                        style: AppTypography.bodyMedium(context).copyWith(
                          color: Colors.grey[600],
                        ),
                      ),
                    ],
                    if (distanceKm != null && estimatedMinutes != null)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: Container(
                          width: 4,
                          height: 4,
                          decoration: BoxDecoration(
                            color: Colors.grey[400],
                            shape: BoxShape.circle,
                          ),
                        ),
                      ),
                    if (estimatedMinutes != null) ...[
                      Icon(Icons.access_time, size: 16, color: Colors.grey[600]),
                      const SizedBox(width: 4),
                      Text(
                        '$estimatedMinutes min',
                        style: AppTypography.bodyMedium(context).copyWith(
                          color: Colors.grey[600],
                        ),
                      ),
                    ],
                  ],
                ),
              
              const SizedBox(height: 12),
              
              // Prix avec surge
              Row(
                children: [
                  Text(
                    '${booking.estimatedPrice?.toStringAsFixed(0) ?? '0'} FCFA',
                    style: AppTypography.h2(context).copyWith(
                      color: AppTheme.primaryOrange,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (booking.surgeMultiplier != null && booking.surgeMultiplier! > 1.0)
                    SurgeBadge(multiplier: booking.surgeMultiplier!),
                ],
              ),
              
              const SizedBox(height: 12),
              
              // Type de service et date
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: _getServiceTypeColor(booking.serviceType).withOpacity(0.1),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      _getServiceTypeLabel(booking.serviceType),
                      style: AppTypography.label(context).copyWith(
                        color: _getServiceTypeColor(booking.serviceType),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  if (booking.pickupTime != null) ...[
                    const SizedBox(width: 8),
                    Icon(Icons.calendar_today, size: 14, color: Colors.grey[600]),
                    const SizedBox(width: 4),
                    Text(
                      DateFormat('dd/MM HH:mm').format(booking.pickupTime!),
                      style: AppTypography.caption(context),
                    ),
                  ],
                ],
              ),
              
              const SizedBox(height: 16),
              
              // Actions
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: onReject,
                      icon: const Icon(Icons.close, size: 18),
                      label: const Text('Refuser'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.error,
                        side: const BorderSide(color: AppColors.error),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: ElevatedButton.icon(
                      onPressed: onAccept,
                      icon: const Icon(Icons.check, size: 18),
                      label: const Text('Accepter'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.success,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        elevation: 2,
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

---

## 3. Surge Badge Widget

```dart
// lib/core/widgets/common/surge_badge.dart
import 'package:flutter/material.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_typography.dart';

class SurgeBadge extends StatelessWidget {
  final double multiplier;
  
  const SurgeBadge({
    super.key,
    required this.multiplier,
  });
  
  Color get _color {
    if (multiplier >= 1.5) return AppColors.surgeHigh;
    if (multiplier >= 1.15) return AppColors.surgeMedium;
    return AppColors.surgeLow;
  }
  
  @override
  Widget build(BuildContext context) {
    final percentage = ((multiplier - 1) * 100).toInt();
    
    return Container(
      margin: const EdgeInsets.only(left: 8),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: _color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: _color, width: 1),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.local_fire_department, size: 14, color: _color),
          const SizedBox(width: 4),
          Text(
            '+$percentage%',
            style: AppTypography.label(context).copyWith(
              color: _color,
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

## 4. Match Score Indicator (Grand)

```dart
// lib/core/widgets/common/match_score_indicator.dart
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_typography.dart';

class MatchScoreIndicator extends StatelessWidget {
  final double score; // 0.0 - 1.0
  final String title;
  final List<MatchFactor>? factors;
  
  const MatchScoreIndicator({
    super.key,
    required this.score,
    required this.title,
    this.factors,
  });
  
  Color get _color {
    if (score >= 0.8) return AppColors.matchExcellent;
    if (score >= 0.6) return AppColors.matchGood;
    if (score >= 0.4) return AppColors.matchFair;
    return AppColors.matchPoor;
  }
  
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: _color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _color, width: 2),
      ),
      child: Column(
        children: [
          Text(
            title,
            style: AppTypography.label(context).copyWith(
              color: Colors.grey[600],
            ),
          ),
          const SizedBox(height: 8),
          // Score circulaire
          Stack(
            alignment: Alignment.center,
            children: [
              SizedBox(
                width: 120,
                height: 120,
                child: CircularProgressIndicator(
                  value: score,
                  strokeWidth: 12,
                  backgroundColor: Colors.grey[200],
                  valueColor: AlwaysStoppedAnimation<Color>(_color),
                ),
              ),
              Column(
                children: [
                  Text(
                    '${(score * 100).toInt()}',
                    style: GoogleFonts.inter(
                      fontSize: 36,
                      fontWeight: FontWeight.w700,
                      color: _color,
                    ),
                  ),
                  Text(
                    '%',
                    style: GoogleFonts.inter(
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                      color: _color,
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 16),
          // Facteurs de score
          if (factors != null && factors!.isNotEmpty) ...[
            const Divider(),
            const SizedBox(height: 12),
            ...factors!.map((factor) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    factor.label,
                    style: AppTypography.bodyMedium(context),
                  ),
                  Row(
                    children: [
                      if (factor.positive)
                        Icon(Icons.add, size: 16, color: AppColors.success)
                      else
                        Icon(Icons.remove, size: 16, color: AppColors.error),
                      const SizedBox(width: 4),
                      Text(
                        '${factor.points.toStringAsFixed(1)} pts',
                        style: AppTypography.bodyMedium(context).copyWith(
                          fontWeight: FontWeight.w600,
                          color: factor.positive ? AppColors.success : AppColors.error,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            )),
          ],
        ],
      ),
    );
  }
}

class MatchFactor {
  final String label;
  final double points;
  final bool positive;
  
  MatchFactor({
    required this.label,
    required this.points,
    this.positive = true,
  });
}
```

---

## 5. Preferences Panel Widget

```dart
// lib/core/widgets/driver/preferences_panel.dart
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../core/models/driver_preferences_model.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/app_typography.dart';

class PreferencesPanel extends StatelessWidget {
  final DriverPreferences preferences;
  final VoidCallback? onEdit;
  
  const PreferencesPanel({
    super.key,
    required this.preferences,
    this.onEdit,
  });
  
  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.all(16),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Préférences actives',
                  style: AppTypography.h3(context),
                ),
                if (onEdit != null)
                  TextButton.icon(
                    onPressed: onEdit,
                    icon: const Icon(Icons.edit, size: 16),
                    label: const Text('Modifier'),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            
            // Rayon maximum
            _buildPreferenceRow(
              context,
              icon: Icons.radio_button_checked,
              label: 'Rayon maximum',
              value: '${preferences.maxDistanceKm.toStringAsFixed(0)} km',
            ),
            
            const SizedBox(height: 12),
            
            // Types de service
            _buildPreferenceRow(
              context,
              icon: Icons.directions_car,
              label: 'Types de service',
              value: preferences.preferredServiceTypes.isEmpty
                  ? 'Tous'
                  : preferences.preferredServiceTypes.join(', '),
            ),
            
            const SizedBox(height: 12),
            
            // Heures préférées
            if (preferences.preferredHours.isNotEmpty)
              _buildPreferenceRow(
                context,
                icon: Icons.access_time,
                label: 'Heures préférées',
                value: _formatHours(preferences.preferredHours),
              ),
            
            const SizedBox(height: 12),
            
            // Zones préférées
            if (preferences.preferredZones.isNotEmpty)
              _buildPreferenceRow(
                context,
                icon: Icons.location_on,
                label: 'Zones préférées',
                value: '${preferences.preferredZones.length} zone(s)',
              ),
            
            const SizedBox(height: 12),
            
            // Auto-accept
            _buildPreferenceRow(
              context,
              icon: Icons.auto_awesome,
              label: 'Auto-accept',
              value: preferences.autoAcceptEnabled
                  ? '${preferences.favoriteClientIds.length} client(s)'
                  : 'Désactivé',
            ),
          ],
        ),
      ),
    );
  }
  
  Widget _buildPreferenceRow(
    BuildContext context, {
    required IconData icon,
    required String label,
    required String value,
  }) {
    return Row(
      children: [
        Icon(icon, size: 20, color: AppTheme.primaryOrange),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            label,
            style: AppTypography.bodyMedium(context),
          ),
        ),
        Text(
          value,
          style: AppTypography.bodyMedium(context).copyWith(
            fontWeight: FontWeight.w600,
            color: AppTheme.primaryOrange,
          ),
        ),
      ],
    );
  }
  
  String _formatHours(List<int> hours) {
    if (hours.isEmpty) return 'Toutes';
    if (hours.length == 24) return '24h/24';
    
    hours.sort();
    final ranges = <String>[];
    int? start;
    int? end;
    
    for (final hour in hours) {
      if (start == null) {
        start = hour;
        end = hour;
      } else if (hour == end! + 1) {
        end = hour;
      } else {
        ranges.add(start == end ? '$starth' : '${start}h-${end}h');
        start = hour;
        end = hour;
      }
    }
    if (start != null) {
      ranges.add(start == end ? '${start}h' : '${start}h-${end}h');
    }
    
    return ranges.join(', ');
  }
}
```

---

## 6. Driver Match Model

```dart
// lib/features/matching/models/driver_match.dart
class DriverMatch {
  final String driverId;
  final Driver driver;
  final double matchScore;
  final double distanceKm;
  final int estimatedMinutes;
  final List<MatchFactor> factors;
  final bool hasHistoryTogether;
  final int ridesTogether;
  
  DriverMatch({
    required this.driverId,
    required this.driver,
    required this.matchScore,
    required this.distanceKm,
    required this.estimatedMinutes,
    required this.factors,
    this.hasHistoryTogether = false,
    this.ridesTogether = 0,
  });
  
  factory DriverMatch.fromJson(Map<String, dynamic> json) {
    return DriverMatch(
      driverId: json['driverId'] as String,
      driver: Driver.fromJson(json['driver'] as Map<String, dynamic>),
      matchScore: (json['matchScore'] as num).toDouble(),
      distanceKm: (json['distanceKm'] as num).toDouble(),
      estimatedMinutes: json['estimatedMinutes'] as int,
      factors: (json['factors'] as List)
          .map((f) => MatchFactor.fromJson(f))
          .toList(),
      hasHistoryTogether: json['hasHistoryTogether'] as bool? ?? false,
      ridesTogether: json['ridesTogether'] as int? ?? 0,
    );
  }
}

class MatchFactor {
  final String label;
  final double points;
  final bool positive;
  final String? description;
  
  MatchFactor({
    required this.label,
    required this.points,
    this.positive = true,
    this.description,
  });
  
  factory MatchFactor.fromJson(Map<String, dynamic> json) {
    return MatchFactor(
      label: json['label'] as String,
      points: (json['points'] as num).toDouble(),
      positive: json['positive'] as bool? ?? true,
      description: json['description'] as String?,
    );
  }
}
```

---

## 7. Nouvelle Page : Driver Requests Page

```dart
// lib/features/driver/presentation/pages/requests_page.dart
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:riverpod/riverpod.dart';
import '../../../../core/models/booking_model.dart';
import '../../../../core/services/firestore_service.dart';
import '../../../../core/services/matching_service.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/driver/enhanced_request_card.dart';
import '../../../../core/widgets/common/empty_state_widget.dart';

class DriverRequestsPage extends ConsumerStatefulWidget {
  const DriverRequestsPage({super.key});
  
  @override
  ConsumerState<DriverRequestsPage> createState() => _DriverRequestsPageState();
}

class _DriverRequestsPageState extends ConsumerState<DriverRequestsPage> {
  final _firestore = FirestoreService();
  final _matchingService = MatchingService();
  
  double _radiusKm = 10.0;
  String? _selectedServiceType;
  double? _minPrice;
  double? _maxPrice;
  double _minScore = 0.0;
  
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Demandes'),
        actions: [
          IconButton(
            icon: const Icon(Icons.filter_list),
            onPressed: _showFilters,
          ),
        ],
      ),
      body: Column(
        children: [
          // Filtres actifs (chips)
          if (_hasActiveFilters())
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Wrap(
                spacing: 8,
                children: [
                  if (_radiusKm != 10.0)
                    Chip(
                      label: Text('Rayon: ${_radiusKm.toStringAsFixed(0)} km'),
                      onDeleted: () => setState(() => _radiusKm = 10.0),
                    ),
                  if (_selectedServiceType != null)
                    Chip(
                      label: Text('Type: $_selectedServiceType'),
                      onDeleted: () => setState(() => _selectedServiceType = null),
                    ),
                  if (_minScore > 0.0)
                    Chip(
                      label: Text('Score min: ${(_minScore * 100).toInt()}%'),
                      onDeleted: () => setState(() => _minScore = 0.0),
                    ),
                ],
              ),
            ),
          
          // Liste des demandes
          Expanded(
            child: StreamBuilder<List<Booking>>(
              stream: _firestore.watchPendingBookingsNearby(
                driverLat: _getCurrentLat(),
                driverLng: _getCurrentLng(),
                radiusKm: _radiusKm,
                serviceType: _selectedServiceType,
              ),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                
                if (snapshot.hasError) {
                  return Center(
                    child: Text('Erreur: ${snapshot.error}'),
                  );
                }
                
                final bookings = snapshot.data ?? [];
                
                if (bookings.isEmpty) {
                  return EmptyStateWidget(
                    icon: Icons.location_off,
                    title: 'Aucune demande',
                    message: 'Aucune demande dans votre zone pour le moment.',
                    action: () => _showFilters(),
                    actionLabel: 'Ajuster les filtres',
                  );
                }
                
                // Calculer les scores de matching pour chaque demande
                return FutureBuilder<List<DriverMatch>>(
                  future: Future.wait(
                    bookings.map((booking) => _matchingService.calculateMatch(
                      booking: booking,
                      driverId: _getDriverId(),
                    )),
                  ),
                  builder: (context, matchSnapshot) {
                    if (matchSnapshot.connectionState == ConnectionState.waiting) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    
                    final matches = matchSnapshot.data ?? [];
                    
                    // Filtrer par score minimum
                    final filteredMatches = matches.where((m) => 
                      m.matchScore >= _minScore
                    ).toList();
                    
                    // Trier par score (meilleur en premier)
                    filteredMatches.sort((a, b) => 
                      b.matchScore.compareTo(a.matchScore)
                    );
                    
                    if (filteredMatches.isEmpty) {
                      return EmptyStateWidget(
                        icon: Icons.filter_alt_off,
                        title: 'Aucun résultat',
                        message: 'Aucune demande ne correspond à vos critères.',
                        action: () => _showFilters(),
                        actionLabel: 'Modifier les filtres',
                      );
                    }
                    
                    return RefreshIndicator(
                      onRefresh: () async {
                        setState(() {});
                      },
                      child: ListView.builder(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        itemCount: filteredMatches.length,
                        itemBuilder: (context, index) {
                          final match = filteredMatches[index];
                          final booking = bookings.firstWhere(
                            (b) => b.bookingId == match.driverId,
                          );
                          
                          return EnhancedRequestCard(
                            booking: booking,
                            matchScore: match.matchScore,
                            distanceKm: match.distanceKm,
                            estimatedMinutes: match.estimatedMinutes,
                            isNew: index == 0, // Première demande = nouvelle
                            onAccept: () => _acceptBooking(booking),
                            onReject: () => _rejectBooking(booking),
                            onDetails: () => _showDetails(booking, match),
                          );
                        },
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
  
  bool _hasActiveFilters() {
    return _radiusKm != 10.0 || 
           _selectedServiceType != null || 
           _minScore > 0.0;
  }
  
  void _showFilters() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => _FiltersSheet(
        radiusKm: _radiusKm,
        serviceType: _selectedServiceType,
        minScore: _minScore,
        onApply: (radius, type, score) {
          setState(() {
            _radiusKm = radius;
            _selectedServiceType = type;
            _minScore = score;
          });
          Navigator.pop(context);
        },
      ),
    );
  }
  
  void _acceptBooking(Booking booking) {
    // Logique d'acceptation
  }
  
  void _rejectBooking(Booking booking) {
    // Logique de refus
  }
  
  void _showDetails(Booking booking, DriverMatch match) {
    // Naviguer vers la page de détails
  }
  
  double _getCurrentLat() {
    // Récupérer la latitude actuelle
    return 0.0;
  }
  
  double _getCurrentLng() {
    // Récupérer la longitude actuelle
    return 0.0;
  }
  
  String? _getDriverId() {
    // Récupérer l'ID du chauffeur
    return null;
  }
}

class _FiltersSheet extends StatefulWidget {
  final double radiusKm;
  final String? serviceType;
  final double minScore;
  final Function(double, String?, double) onApply;
  
  const _FiltersSheet({
    required this.radiusKm,
    required this.serviceType,
    required this.minScore,
    required this.onApply,
  });
  
  @override
  State<_FiltersSheet> createState() => _FiltersSheetState();
}

class _FiltersSheetState extends State<_FiltersSheet> {
  late double _radiusKm;
  String? _serviceType;
  late double _minScore;
  
  @override
  void initState() {
    super.initState();
    _radiusKm = widget.radiusKm;
    _serviceType = widget.serviceType;
    _minScore = widget.minScore;
  }
  
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Container(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Filtres',
              style: GoogleFonts.inter(
                fontSize: 24,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 24),
            
            // Rayon
            Text(
              'Rayon maximum: ${_radiusKm.toStringAsFixed(0)} km',
              style: GoogleFonts.inter(fontSize: 16, fontWeight: FontWeight.w600),
            ),
            Slider(
              value: _radiusKm,
              min: 5,
              max: 30,
              divisions: 25,
              label: '${_radiusKm.toStringAsFixed(0)} km',
              onChanged: (value) => setState(() => _radiusKm = value),
            ),
            
            const SizedBox(height: 24),
            
            // Type de service
            Text(
              'Type de service',
              style: GoogleFonts.inter(fontSize: 16, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                _buildServiceTypeChip('SIMPLE', 'Simple'),
                _buildServiceTypeChip('STANDARD', 'Standard'),
                _buildServiceTypeChip('VIP', 'VIP'),
              ],
            ),
            
            const SizedBox(height: 24),
            
            // Score minimum
            Text(
              'Score minimum: ${(_minScore * 100).toInt()}%',
              style: GoogleFonts.inter(fontSize: 16, fontWeight: FontWeight.w600),
            ),
            Slider(
              value: _minScore,
              min: 0,
              max: 1,
              divisions: 20,
              label: '${(_minScore * 100).toInt()}%',
              onChanged: (value) => setState(() => _minScore = value),
            ),
            
            const SizedBox(height: 24),
            
            // Bouton appliquer
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () => widget.onApply(_radiusKm, _serviceType, _minScore),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.primaryOrange,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                ),
                child: const Text('Appliquer les filtres'),
              ),
            ),
          ],
        ),
      ),
    );
  }
  
  Widget _buildServiceTypeChip(String value, String label) {
    final isSelected = _serviceType == value;
    return FilterChip(
      label: Text(label),
      selected: isSelected,
      onSelected: (selected) {
        setState(() {
          _serviceType = selected ? value : null;
        });
      },
    );
  }
}
```

---

## 8. Nouvelle Page : Match Details Page

```dart
// lib/features/matching/presentation/pages/match_details_page.dart
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../core/models/booking_model.dart';
import '../../../core/widgets/common/match_score_indicator.dart';
import '../../models/driver_match.dart';
import '../../../core/theme/app_theme.dart';

class MatchDetailsPage extends StatelessWidget {
  final Booking booking;
  final DriverMatch match;
  
  const MatchDetailsPage({
    super.key,
    required this.booking,
    required this.match,
  });
  
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Détails de la demande'),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Score de matching (grand)
            MatchScoreIndicator(
              score: match.matchScore,
              title: 'Score de compatibilité',
              factors: match.factors,
            ),
            
            const SizedBox(height: 24),
            
            // Détails de la demande
            _buildSection(
              context,
              title: 'Détails de la demande',
              children: [
                _buildDetailRow(
                  context,
                  icon: Icons.location_on,
                  label: 'Départ',
                  value: booking.pickupAddress ?? 'Non spécifié',
                ),
                _buildDetailRow(
                  context,
                  icon: Icons.place,
                  label: 'Destination',
                  value: booking.destinationAddress ?? 'Non spécifié',
                ),
                _buildDetailRow(
                  context,
                  icon: Icons.straighten,
                  label: 'Distance',
                  value: '${match.distanceKm.toStringAsFixed(1)} km',
                ),
                _buildDetailRow(
                  context,
                  icon: Icons.access_time,
                  label: 'Temps estimé',
                  value: '${match.estimatedMinutes} minutes',
                ),
                _buildDetailRow(
                  context,
                  icon: Icons.attach_money,
                  label: 'Prix estimé',
                  value: '${booking.estimatedPrice?.toStringAsFixed(0) ?? '0'} FCFA',
                ),
              ],
            ),
            
            const SizedBox(height: 24),
            
            // Historique avec ce client
            if (match.hasHistoryTogether)
              _buildSection(
                context,
                title: 'Historique',
                children: [
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppTheme.primaryGreen.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.history,
                          color: AppTheme.primaryGreen,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Vous avez déjà travaillé avec ce client',
                                style: GoogleFonts.inter(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              Text(
                                '${match.ridesTogether} course(s) ensemble',
                                style: GoogleFonts.inter(
                                  fontSize: 12,
                                  color: Colors.grey[600],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            
            const SizedBox(height: 24),
            
            // Actions
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(context),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                    ),
                    child: const Text('Retour'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 2,
                  child: ElevatedButton(
                    onPressed: () {
                      // Accepter la demande
                      Navigator.pop(context, true);
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.primaryOrange,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                    ),
                    child: const Text('Accepter'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
  
  Widget _buildSection(
    BuildContext context, {
    required String title,
    required List<Widget> children,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: GoogleFonts.inter(
            fontSize: 20,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 12),
        ...children,
      ],
    );
  }
  
  Widget _buildDetailRow(
    BuildContext context, {
    required IconData icon,
    required String label,
    required String value,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          Icon(icon, size: 20, color: Colors.grey[600]),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              label,
              style: GoogleFonts.inter(
                fontSize: 14,
                color: Colors.grey[600],
              ),
            ),
          ),
          Text(
            value,
            style: GoogleFonts.inter(
              fontSize: 14,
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

## 9. Nouvelle Page : Preferences Page

```dart
// lib/features/driver/presentation/pages/preferences_page.dart
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import '../../../core/models/driver_preferences_model.dart';
import '../../../core/services/driver_preferences_service.dart';
import '../../../core/theme/app_theme.dart';

class DriverPreferencesPage extends StatefulWidget {
  const DriverPreferencesPage({super.key});
  
  @override
  State<DriverPreferencesPage> createState() => _DriverPreferencesPageState();
}

class _DriverPreferencesPageState extends State<DriverPreferencesPage> {
  final _preferencesService = DriverPreferencesService();
  DriverPreferences? _preferences;
  bool _isLoading = true;
  bool _isSaving = false;
  
  @override
  void initState() {
    super.initState();
    _loadPreferences();
  }
  
  Future<void> _loadPreferences() async {
    final prefs = await _preferencesService.getPreferences();
    setState(() {
      _preferences = prefs;
      _isLoading = false;
    });
  }
  
  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }
    
    return Scaffold(
      appBar: AppBar(
        title: const Text('Préférences'),
        actions: [
          if (_isSaving)
            const Padding(
              padding: EdgeInsets.all(16),
              child: SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            )
          else
            TextButton(
              onPressed: _savePreferences,
              child: const Text('Enregistrer'),
            ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Rayon maximum
            _buildSection(
              context,
              title: 'Rayon maximum',
              child: Column(
                children: [
                  Text(
                    '${_preferences!.maxDistanceKm.toStringAsFixed(0)} km',
                    style: GoogleFonts.inter(
                      fontSize: 24,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.primaryOrange,
                    ),
                  ),
                  Slider(
                    value: _preferences!.maxDistanceKm,
                    min: 5,
                    max: 30,
                    divisions: 25,
                    label: '${_preferences!.maxDistanceKm.toStringAsFixed(0)} km',
                    onChanged: (value) {
                      setState(() {
                        _preferences = _preferences!.copyWith(maxDistanceKm: value);
                      });
                    },
                  ),
                ],
              ),
            ),
            
            const SizedBox(height: 24),
            
            // Types de service
            _buildSection(
              context,
              title: 'Types de service préférés',
              child: Column(
                children: [
                  _buildServiceTypeCheckbox('SIMPLE', 'Taxi Simple'),
                  _buildServiceTypeCheckbox('STANDARD', 'Taxi Standard'),
                  _buildServiceTypeCheckbox('VIP', 'Taxi VIP'),
                ],
              ),
            ),
            
            const SizedBox(height: 24),
            
            // Heures préférées
            _buildSection(
              context,
              title: 'Heures préférées',
              child: Column(
                children: [
                  Text(
                    'Sélectionnez les heures où vous souhaitez recevoir des demandes',
                    style: GoogleFonts.inter(fontSize: 14, color: Colors.grey[600]),
                  ),
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: List.generate(24, (index) {
                      final isSelected = _preferences!.preferredHours.contains(index);
                      return FilterChip(
                        label: Text('${index}h'),
                        selected: isSelected,
                        onSelected: (selected) {
                          setState(() {
                            final hours = List<int>.from(_preferences!.preferredHours);
                            if (selected) {
                              hours.add(index);
                            } else {
                              hours.remove(index);
                            }
                            _preferences = _preferences!.copyWith(preferredHours: hours);
                          });
                        },
                      );
                    }),
                  ),
                ],
              ),
            ),
            
            const SizedBox(height: 24),
            
            // Auto-accept
            _buildSection(
              context,
              title: 'Auto-accept',
              child: Column(
                children: [
                  SwitchListTile(
                    title: const Text('Activer l\'auto-accept'),
                    subtitle: const Text('Accepter automatiquement les demandes des clients favoris'),
                    value: _preferences!.autoAcceptEnabled,
                    onChanged: (value) {
                      setState(() {
                        _preferences = _preferences!.copyWith(autoAcceptEnabled: value);
                      });
                    },
                  ),
                  if (_preferences!.autoAcceptEnabled) ...[
                    const SizedBox(height: 16),
                    // Liste des clients favoris
                    // (à implémenter)
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
  
  Widget _buildSection(
    BuildContext context, {
    required String title,
    required Widget child,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: GoogleFonts.inter(
            fontSize: 18,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 12),
        child,
      ],
    );
  }
  
  Widget _buildServiceTypeCheckbox(String value, String label) {
    final isSelected = _preferences!.preferredServiceTypes.contains(value);
    return CheckboxListTile(
      title: Text(label),
      value: isSelected,
      onChanged: (selected) {
        setState(() {
          final types = List<String>.from(_preferences!.preferredServiceTypes);
          if (selected == true) {
            types.add(value);
          } else {
            types.remove(value);
          }
          _preferences = _preferences!.copyWith(preferredServiceTypes: types);
        });
      },
    );
  }
  
  Future<void> _savePreferences() async {
    setState(() => _isSaving = true);
    try {
      await _preferencesService.savePreferences(_preferences!);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Préférences enregistrées'),
            backgroundColor: AppTheme.primaryGreen,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Erreur: $e'),
            backgroundColor: AppTheme.errorRed,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }
}
```

---

## 10. Model : Driver Preferences

```dart
// lib/core/models/driver_preferences_model.dart
class DriverPreferences {
  final String driverId;
  final double maxDistanceKm;
  final List<String> preferredServiceTypes;
  final List<int> preferredHours; // 0-23
  final List<LatLng> preferredZones;
  final bool autoAcceptEnabled;
  final List<String> favoriteClientIds;
  final DateTime? updatedAt;
  
  DriverPreferences({
    required this.driverId,
    this.maxDistanceKm = 10.0,
    this.preferredServiceTypes = const [],
    this.preferredHours = const [],
    this.preferredZones = const [],
    this.autoAcceptEnabled = false,
    this.favoriteClientIds = const [],
    this.updatedAt,
  });
  
  DriverPreferences copyWith({
    String? driverId,
    double? maxDistanceKm,
    List<String>? preferredServiceTypes,
    List<int>? preferredHours,
    List<LatLng>? preferredZones,
    bool? autoAcceptEnabled,
    List<String>? favoriteClientIds,
    DateTime? updatedAt,
  }) {
    return DriverPreferences(
      driverId: driverId ?? this.driverId,
      maxDistanceKm: maxDistanceKm ?? this.maxDistanceKm,
      preferredServiceTypes: preferredServiceTypes ?? this.preferredServiceTypes,
      preferredHours: preferredHours ?? this.preferredHours,
      preferredZones: preferredZones ?? this.preferredZones,
      autoAcceptEnabled: autoAcceptEnabled ?? this.autoAcceptEnabled,
      favoriteClientIds: favoriteClientIds ?? this.favoriteClientIds,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
  
  factory DriverPreferences.fromFirestore(Map<String, dynamic> data) {
    return DriverPreferences(
      driverId: data['driverId'] as String,
      maxDistanceKm: (data['maxDistanceKm'] as num?)?.toDouble() ?? 10.0,
      preferredServiceTypes: List<String>.from(data['preferredServiceTypes'] ?? []),
      preferredHours: List<int>.from(data['preferredHours'] ?? []),
      preferredZones: (data['preferredZones'] as List?)
          ?.map((z) => LatLng(z['lat'] as double, z['lng'] as double))
          .toList() ?? [],
      autoAcceptEnabled: data['autoAcceptEnabled'] as bool? ?? false,
      favoriteClientIds: List<String>.from(data['favoriteClientIds'] ?? []),
      updatedAt: (data['updatedAt'] as Timestamp?)?.toDate(),
    );
  }
  
  Map<String, dynamic> toFirestore() {
    return {
      'driverId': driverId,
      'maxDistanceKm': maxDistanceKm,
      'preferredServiceTypes': preferredServiceTypes,
      'preferredHours': preferredHours,
      'preferredZones': preferredZones.map((z) => {
        'lat': z.latitude,
        'lng': z.longitude,
      }).toList(),
      'autoAcceptEnabled': autoAcceptEnabled,
      'favoriteClientIds': favoriteClientIds,
      'updatedAt': FieldValue.serverTimestamp(),
    };
  }
}
```

---

## ✅ Résumé des Nouveaux Composants

### Composants Communs
1. ✅ `ScoreBadge` - Badge de score de matching
2. ✅ `SurgeBadge` - Badge de surge pricing
3. ✅ `MatchScoreIndicator` - Indicateur de score grand format
4. ✅ `EmptyStateWidget` - États vides élégants

### Composants Client
1. ✅ `EnhancedBookingCard` - Card de réservation améliorée
2. ✅ `DriverMatchPreview` - Aperçu du matching chauffeur
3. ✅ `WaitingStatusCard` - Card de statut d'attente

### Composants Chauffeur
1. ✅ `EnhancedRequestCard` - Card de demande améliorée
2. ✅ `PreferencesPanel` - Panel de préférences
3. ✅ `ScoreDisplay` - Affichage de score

### Nouvelles Pages
1. ✅ `DriverRequestsPage` - Page dédiée aux demandes
2. ✅ `MatchDetailsPage` - Page de détails de matching
3. ✅ `DriverPreferencesPage` - Page de préférences
4. ✅ `EarningsAnalyticsPage` - Page d'analytics (à créer)

---

## 🎯 Prochaines Étapes

1. **Créer les modèles** : `DriverPreferences`, `DriverMatch`, `MatchScore`
2. **Créer les services** : `MatchingService`, `DriverScoringService`, `PreferencesService`
3. **Créer les widgets** : Tous les composants listés ci-dessus
4. **Créer les pages** : Nouvelles pages dédiées
5. **Intégrer** : Intégrer dans les pages existantes
6. **Tester** : Tests unitaires et d'intégration

Ces exemples de code sont prêts à être implémentés et peuvent être adaptés selon vos besoins spécifiques !
