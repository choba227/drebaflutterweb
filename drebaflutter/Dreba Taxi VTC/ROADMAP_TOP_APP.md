# Roadmap – Dréba Taxi VTC : pour une app au top

Synthèse des manques et actions prioritaires pour fiabiliser, sécuriser et professionnaliser l’app.

---

## 1. Conformité et légal (priorité haute)

| Élément | État | Action |
|--------|------|--------|
| **Politique de confidentialité** | Absente | Ajouter une page ou un lien vers une URL (obligatoire RGPD + stores). |
| **CGU / Conditions d’utilisation** | Absentes | Rédiger et afficher (écran dédié ou lien). |
| **Mentions légales** | Absentes | Éditeur, hébergeur, contact (ex. dans Paramètres / À propos). |
| **Consentement cookies / tracking** | Non géré | Si analytics ou pub : bandeau consentement + préférences. |
| **Export / suppression des données** | Non vérifié | Vérifier que l’utilisateur peut demander export/suppression (RGPD). |

**Concrètement :**  
- Créer des écrans ou des liens (Paramètres, inscription, footer) vers : Politique de confidentialité, CGU, Mentions légales.  
- Documenter où sont stockées les données (Firebase, etc.) et comment faire une demande d’accès/suppression.

---

## 2. Identité et déploiement Android

| Élément | État | Action |
|--------|------|--------|
| **Application ID** | `com.example.dreba_taxi_vtc` | Remplacer par un ID définitif (ex. `com.dreba.taxivtc` ou `com.votresociete.dreba`) avant publication. |
| **Signature release** | Optionnelle (key.properties) | Pour publier sur le Play Store : configurer `key.properties` et signing release. |
| **README projet** | Absent à la racine | Ajouter un README avec : description, prérequis, comment lancer (flutter run), variables d’environnement (Maps, Sentry, etc.). |

---

## 3. Monitoring et erreurs en production

| Élément | État | Action |
|--------|------|--------|
| **Sentry** | Documenté dans README | En prod : `--dart-define=SENTRY_DSN=...` (voir README). |
| **Analytics / événements** | ✅ Firebase Analytics ajouté | `AppAnalyticsService` : login, setUserRole, logBookingCreated. Événements envoyés depuis hello_page, booking_publication_page, quick_booking_page. |

---

## 4. Tests

| Élément | État | Action |
|--------|------|--------|
| **Tests unitaires** | Quasi absents (sauf MapBounds + AppAnimations) | Ajouter des tests pour : `WalletService`, règles de prix, `isServiceBlockedByDebt`, services métier critiques. |
| **Tests widget** | Très limités | Couvrir les composants réutilisables et écrans sensibles (portefeuille, réservation). |
| **Tests d’intégration** | Absents | Au moins un parcours critique (ex. login → réservation ou recharge) pour détecter les régressions. |

---

## 5. Fonctionnalités à finaliser

| Élément | Fichier / zone | Action |
|--------|----------------|--------|
| **Notification des contacts (partage de trajet)** | `ride_sharing_service.dart` | Commentaire « Notifier les contacts (à implémenter avec API SMS/WhatsApp) » : soit implémenter l’envoi SMS/WhatsApp, soit retirer ou désactiver la fonctionnalité et l’indiquer clairement à l’utilisateur. |

---

## 6. UX et robustesse

| Élément | État | Action |
|--------|------|--------|
| **Connexion réseau** | Vérifiée à l’onboarding et aux logins | En cas de perte de réseau en cours d’usage : afficher un bandeau ou un message (ex. « Pas de connexion ») et éviter des écrans vides ou des erreurs opaques. |
| **Accessibilité** | Peu ou pas de sémantique | Ajouter `semanticsLabel` (et si besoin `Semantics`) sur les boutons, champs et zones importantes pour le lecteur d’écran et les bonnes pratiques d’accessibilité. |
| **Gestion d’erreurs** | Présente mais dispersée | Centraliser les messages utilisateur (réseau, serveur, paiement) et proposer des actions claires (réessayer, contacter le support). |

---

## 7. Sécurité et configuration

| Élément | État | Action |
|--------|------|--------|
| **Clés API** | Google Maps, ImgBB, etc. en config / dart-define | S’assurer qu’aucune clé sensible n’est en dur dans le code ; utiliser `--dart-define` ou un mécanisme sécurisé, et documenter dans le README. |
| **Firebase Rules** | À vérifier côté projet | Vérifier que les règles Firestore et Storage sont restrictives (lecture/écriture selon auth et rôles). |

---

## 8. Résumé des priorités

1. **Immédiat (avant publication stores)**  
   - Changer l’applicationId Android.  
   - Ajouter Politique de confidentialité + CGU (au moins des liens).  
   - Activer Sentry en prod (dart-define).  
   - Vérifier la signature release et le build release.

2. **Court terme**  
   - README projet.  
   - Analytics (événements clés).  
   - Gestion « pas de réseau » visible en usage.  
   - Finaliser ou désactiver le partage de trajet (notification contacts).

3. **Moyen terme**  
   - Tests unitaires sur services critiques (wallet, prix, blocage -2000).  
   - Un parcours d’intégration (ex. réservation ou recharge).  
   - Accessibilité (labels, contraste, navigation).  
   - Export / suppression des données (RGPD).

En faisant ces points, l’app sera plus fiable, conforme et prête pour un usage professionnel et une mise en avant (stores et utilisateurs).
