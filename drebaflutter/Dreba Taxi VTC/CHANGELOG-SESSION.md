# Changelog de la session — Dréba VTC

## ✅ Vérifié et finalisé

### Sécurité (ne gâte rien)
- **Clés API** : `GoogleMapsConfig` utilise `String.fromEnvironment('GOOGLE_MAPS_API_KEY')` — documenté dans `SECURITE.md`
- **Firestore rules** : `contactMessages` — auth + validation message ≤ 5000 caractères
- **Logs** : FCM token et numéros de téléphone retirés des logs dans `NotificationService`
- **SECURITE.md** : Guide complet (Dart, Android, iOS, Web)

### Haptic feedback
- `cancel_booking_dialog` : sélection, confirmation annulation, appel DREBA
- `add_favorite_place_dialog`, `contact_page`, `client_login_page`
- `driver_dashboard_page` : accepter/refuser, online/offline
- `driver_selection_page` : terminer course, créer réservation
- `reservation_page` : soumettre réservation
- `empty_state_widget` : boutons d'action

### Priorités UX
- **Onboarding** : 3ᵉ slide « Choisissez votre taxi » — Simple, Standard, VIP avec descriptions
- **PopScope** : `reservation_page` et `contact_page` — confirmation avant sortie si données non sauvegardées
- **Empty state réseau** : icône « Réessayer » adaptée (Icons.refresh_rounded)

### Fichiers modifiés

| Fichier | Changements |
|---------|-------------|
| `lib/core/config/google_maps_config.dart` | String.fromEnvironment |
| `lib/core/services/notification_service.dart` | Logs sensibles retirés |
| `lib/core/widgets/empty_state_widget.dart` | Haptic + buttonIcon (refresh pour Réessayer) |
| `lib/core/utils/haptic_feedback_helper.dart` | (existant) |
| `lib/features/onboarding/.../onboarding_page.dart` | Slide 3 catégories |
| `lib/features/reservation/.../reservation_page.dart` | PopScope + haptic |
| `lib/features/reservation/.../cancel_booking_dialog.dart` | Haptic |
| `lib/features/reservation/.../driver_selection_page.dart` | Haptic |
| `lib/features/contact/.../contact_page.dart` | PopScope + haptic |
| `lib/features/client/.../add_favorite_place_dialog.dart` | Haptic |
| `lib/features/auth/.../client_login_page.dart` | Haptic |
| `lib/features/driver/.../driver_dashboard_page.dart` | Haptic |
| `firestore.rules` | contactMessages validation |
| `SECURITE.md` | Guide sécurité |

### Commandes utiles

```bash
# Production — clés API
flutter build apk --dart-define=GOOGLE_MAPS_API_KEY=xxx --dart-define=IMGBB_API_KEY=xxx

# Déployer règles Firestore
firebase deploy --only firestore:rules
```
