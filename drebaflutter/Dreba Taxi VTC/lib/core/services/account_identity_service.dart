import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart' show debugPrint;

import '../models/client_model.dart';
import '../models/driver_model.dart';

/// Résolution intelligente des comptes : un numéro = un compte, anti-doublon et anti-fantôme.
class AccountIdentityService {
  AccountIdentityService({FirebaseFirestore? firestore})
      : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  static const String clientsCollection = 'clients';
  static const String driversCollection = 'drivers';

  String normalizePhone(String phone) {
    final digits = phone.replaceAll(RegExp(r'\D'), '');
    if (digits.length == 11 && digits.startsWith('227')) {
      return digits.substring(3);
    }
    if (digits.length == 8) return digits;
    return digits.length > 8 ? digits.substring(digits.length - 8) : digits;
  }

  String phoneToE164(String phone) {
    final n = normalizePhone(phone);
    if (n.length != 8) return phone;
    return '+227$n';
  }

  /// Variantes courantes du champ `phone` en base (8 chiffres / E.164).
  List<String> phoneLookupValues(String phone) {
    final normalized = normalizePhone(phone);
    if (normalized.length != 8) {
      final digits = phone.replaceAll(RegExp(r'\D'), '');
      return digits.isEmpty ? const <String>[] : <String>[digits];
    }
    return <String>[
      normalized,
      '+227$normalized',
      '227$normalized',
    ];
  }

  Future<DocumentSnapshot<Map<String, dynamic>>?> _findByPhoneField({
    required String collection,
    required String normalizedPhone,
  }) async {
    for (final value in phoneLookupValues(normalizedPhone)) {
      final byPhone = await _firestore
          .collection(collection)
          .where('phone', isEqualTo: value)
          .limit(1)
          .get();
      if (byPhone.docs.isNotEmpty) return byPhone.docs.first;
    }
    return null;
  }

  /// Recherche client : doc id, champ phone, ou firebaseUid.
  /// Propage les erreurs Firestore/réseau (ne pas les masquer en `null`).
  Future<DocumentSnapshot<Map<String, dynamic>>?> findClientDoc({
    String? clientId,
    String? phone,
    String? firebaseUid,
  }) async {
    if (clientId != null && clientId.trim().isNotEmpty) {
      final doc =
          await _firestore.collection(clientsCollection).doc(clientId.trim()).get();
      if (doc.exists) return doc;
    }

    final normalized = phone != null ? normalizePhone(phone) : null;
    if (normalized != null && normalized.length == 8) {
      final byId =
          await _firestore.collection(clientsCollection).doc(normalized).get();
      if (byId.exists) return byId;

      final byPhone = await _findByPhoneField(
        collection: clientsCollection,
        normalizedPhone: normalized,
      );
      if (byPhone != null) return byPhone;
    }

    if (firebaseUid != null && firebaseUid.trim().isNotEmpty) {
      final byUid = await _firestore
          .collection(clientsCollection)
          .where('firebaseUid', isEqualTo: firebaseUid.trim())
          .limit(1)
          .get();
      if (byUid.docs.isNotEmpty) return byUid.docs.first;
    }
    return null;
  }

  Future<Client?> findClient({
    String? clientId,
    String? phone,
    String? firebaseUid,
  }) async {
    final doc = await findClientDoc(
      clientId: clientId,
      phone: phone,
      firebaseUid: firebaseUid,
    );
    if (doc == null) return null;
    return Client.fromFirestore(doc);
  }

  /// Recherche chauffeur : doc id, champ phone, ou firebaseUid.
  /// Propage les erreurs Firestore/réseau (ne pas les masquer en `null`).
  Future<DocumentSnapshot<Map<String, dynamic>>?> findDriverDoc({
    String? driverId,
    String? phone,
    String? firebaseUid,
  }) async {
    if (driverId != null && driverId.trim().isNotEmpty) {
      final doc =
          await _firestore.collection(driversCollection).doc(driverId.trim()).get();
      if (doc.exists) return doc;
    }

    final normalized = phone != null ? normalizePhone(phone) : null;
    if (normalized != null && normalized.length == 8) {
      // Les comptes chauffeur sont stockés en drivers/{phone8}.
      final byId =
          await _firestore.collection(driversCollection).doc(normalized).get();
      if (byId.exists) return byId;

      final byPhone = await _findByPhoneField(
        collection: driversCollection,
        normalizedPhone: normalized,
      );
      if (byPhone != null) return byPhone;
    }

    if (firebaseUid != null && firebaseUid.trim().isNotEmpty) {
      final byUidDoc =
          await _firestore.collection(driversCollection).doc(firebaseUid.trim()).get();
      if (byUidDoc.exists) return byUidDoc;

      final byUid = await _firestore
          .collection(driversCollection)
          .where('firebaseUid', isEqualTo: firebaseUid.trim())
          .limit(1)
          .get();
      if (byUid.docs.isNotEmpty) return byUid.docs.first;
    }
    return null;
  }

  Future<Driver?> findDriver({
    String? driverId,
    String? phone,
    String? firebaseUid,
  }) async {
    final doc = await findDriverDoc(
      driverId: driverId,
      phone: phone,
      firebaseUid: firebaseUid,
    );
    if (doc == null) return null;
    return Driver.fromFirestore(doc);
  }

  /// Vérifie l'existence d'un client. Propage les erreurs réseau/Firestore
  /// (ne jamais les traiter comme « compte inexistant »).
  Future<bool> clientPhoneExists(String phone) async {
    final normalized = normalizePhone(phone);
    if (normalized.length != 8) return false;

    final byId =
        await _firestore.collection(clientsCollection).doc(normalized).get();
    if (byId.exists) return true;

    final byPhone = await _findByPhoneField(
      collection: clientsCollection,
      normalizedPhone: normalized,
    );
    return byPhone != null;
  }

  /// Vérifie l'existence d'un chauffeur. Propage les erreurs réseau/Firestore.
  Future<bool> driverPhoneExists(String phone) async {
    final normalized = normalizePhone(phone);
    if (normalized.length != 8) return false;

    final byId =
        await _firestore.collection(driversCollection).doc(normalized).get();
    if (byId.exists) return true;

    final byPhone = await _findByPhoneField(
      collection: driversCollection,
      normalizedPhone: normalized,
    );
    return byPhone != null;
  }

  /// Un numéro ne peut pas être client ET chauffeur.
  Future<void> assertPhoneFreeForClientRegistration(String phone) async {
    final normalized = normalizePhone(phone);
    if (normalized.length != 8) {
      throw Exception('Numéro de téléphone invalide (8 chiffres requis).');
    }
    if (await clientPhoneExists(normalized)) {
      throw Exception(
        'Ce numéro est déjà inscrit comme client. Connectez-vous avec votre mot de passe.',
      );
    }
    if (await driverPhoneExists(normalized)) {
      throw Exception(
        'Ce numéro est déjà utilisé comme compte chauffeur. Un numéro ne peut pas servir pour les deux.',
      );
    }
  }

  Future<void> assertPhoneFreeForDriverRegistration(String phone) async {
    final normalized = normalizePhone(phone);
    if (normalized.length != 8) {
      throw Exception('Numéro de téléphone invalide (8 chiffres requis).');
    }
    if (await clientPhoneExists(normalized)) {
      throw Exception(
        'Ce numéro est déjà inscrit comme client. Un compte ne peut pas être client et chauffeur.',
      );
    }
    if (await driverPhoneExists(normalized)) {
      throw Exception(
        'Ce numéro est déjà utilisé comme chauffeur. Connectez-vous avec votre mot de passe.',
      );
    }
  }

  /// Compte créé sans OTP ou profil incomplet (connexion téléphone + mot de passe).
  bool isIncompleteClient(Map<String, dynamic> data) {
    if (data['phoneVerified'] == true) return false;
    final status = (data['accountStatus'] ?? '').toString();
    if (status == 'incomplete') return true;

    final phone = (data['phone'] ?? '').toString();
    // Brouillon OAuth/email (clients/{uid}) : connexion via Google/Apple/email, pas téléphone.
    if (phone == '00000000') return false;

    final pinHash = data['pinHash'];
    if (pinHash == null) return true;
    if (pinHash.toString().trim().isEmpty) return true;
    return false;
  }

  /// Brouillon OAuth abandonné (phone placeholder, pas de mot de passe local).
  bool isPlaceholderOAuthClientDoc(Map<String, dynamic> data) {
    final phone = (data['phone'] ?? '').toString();
    if (phone != '00000000') return false;
    if (data['phoneVerified'] == true) return false;
    final pinHash = (data['pinHash'] ?? '').toString().trim();
    if (pinHash.isNotEmpty) return false;
    final status = (data['accountStatus'] ?? '').toString();
    if (status == 'active') return false;
    return true;
  }

  /// Supprime les docs client brouillon liés à un uid Firebase (évite les fantômes).
  Future<void> cleanupAbandonedPlaceholderClientsForUid(String firebaseUid) async {
    if (firebaseUid.trim().isEmpty) return;
    try {
      final uid = firebaseUid.trim();
      final direct =
          await _firestore.collection(clientsCollection).doc(uid).get();
      if (direct.exists &&
          isPlaceholderOAuthClientDoc(direct.data() ?? const {})) {
        await direct.reference.delete();
      }

      final byUid = await _firestore
          .collection(clientsCollection)
          .where('firebaseUid', isEqualTo: uid)
          .get();
      for (final doc in byUid.docs) {
        final data = doc.data();
        if (isPlaceholderOAuthClientDoc(data)) {
          await doc.reference.delete();
        }
      }
    } catch (e) {
      debugPrint('AccountIdentityService cleanupPlaceholder: $e');
    }
  }

  /// Abandon d'inscription OAuth : supprime le brouillon si le numéro n'a pas été renseigné.
  Future<void> abandonPlaceholderOAuthSignupIfNeeded({
    required String firebaseUid,
    String? phone8,
  }) async {
    if (phone8 != null && phone8.length == 8 && phone8 != '00000000') return;
    await cleanupAbandonedPlaceholderClientsForUid(firebaseUid);
  }

  /// Résout le client à partir de la session locale (répare les IDs obsolètes).
  Future<Client?> resolveClientFromSession({
    String? clientId,
    String? phoneE164,
  }) async {
    return findClient(
      clientId: clientId,
      phone: phoneE164,
    );
  }

  /// Résout le chauffeur à partir de la session locale.
  Future<Driver?> resolveDriverFromSession({
    String? driverId,
    String? phoneE164,
  }) async {
    return findDriver(
      driverId: driverId,
      phone: phoneE164,
    );
  }

  Future<void> linkFirebaseUidToClientDoc({
    required DocumentReference<Map<String, dynamic>> ref,
    required String firebaseUid,
  }) async {
    await ref.set({
      'firebaseUid': firebaseUid,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  Future<void> linkFirebaseUidToDriverDoc({
    required DocumentReference<Map<String, dynamic>> ref,
    required String firebaseUid,
  }) async {
    await ref.set({
      'firebaseUid': firebaseUid,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }
}
