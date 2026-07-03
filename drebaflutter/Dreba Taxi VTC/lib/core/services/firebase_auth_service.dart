import 'dart:async';
import 'dart:convert';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart' show debugPrint, kIsWeb;
import 'package:crypto/crypto.dart';
import 'package:google_sign_in/google_sign_in.dart';
import '../models/driver_model.dart';
import '../models/client_model.dart';
import '../utils/profile_completion_helper.dart';

/// Résultat de l'envoi d'un OTP SMS (Phone Auth).
class PhoneOtpResult {
  final String? verificationId;
  final PhoneAuthCredential? autoCredential;
  final int? resendToken;
  const PhoneOtpResult({
    this.verificationId,
    this.autoCredential,
    this.resendToken,
  });
}

class FirebaseAuthService {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  static bool _googleSignInInitialized = false;

  static const String _googleWebClientId =
      '1093446155626-8g6seha91ouevsvqh5u6n68o960hbc3c.apps.googleusercontent.com';

  Future<void> _ensureGoogleSignInInit() async {
    if (_googleSignInInitialized) return;
    await GoogleSignIn.instance.initialize(
      clientId: kIsWeb ? _googleWebClientId : null,
    );
    _googleSignInInitialized = true;
  }

  /// Hash du PIN (SHA-256). Ne jamais logger ni persister le PIN en clair.
  String hashPin(String pin) {
    final bytes = utf8.encode(pin);
    final digest = sha256.convert(bytes);
    return digest.toString();
  }

  // Normalize phone number (8 chiffres Niger)
  String normalizePhone(String phone) {
    final digits = phone.replaceAll(RegExp(r'\D'), '');
    if (digits.length == 11 && digits.startsWith('227')) {
      return digits.substring(3);
    }
    if (digits.length == 8) {
      return digits;
    }
    return digits.length > 8 ? digits.substring(digits.length - 8) : digits;
  }

  /// Format E.164 pour Firebase Phone Auth (Niger: +227).
  String phoneToE164(String phone) {
    final n = normalizePhone(phone);
    if (n.length != 8) return phone;
    return '+227$n';
  }

  // S'assurer d'être authentifié avant toute opération Firestore
  Future<void> _ensureAuthenticated() async {
    if (_auth.currentUser != null) return;
    try {
      await _auth.signInAnonymously();
    } catch (e) {
      debugPrint('⚠️ Échec Auth Anonyme: $e');
      rethrow;
    }
    if (_auth.currentUser == null) {
      throw Exception(
        'Authentification Firebase indisponible. Vérifiez la configuration Firebase de la version installée.',
      );
    }
  }

  // Client Login
  Future<Client?> loginClient(String phone, String pin) async {
    try {
      await _ensureAuthenticated();

      final normalizedPhone = normalizePhone(phone);
      if (normalizedPhone.length != 8) {
        throw Exception('Numéro de téléphone invalide (8 chiffres requis).');
      }

      final pinHash = hashPin(pin);

      final doc =
          await _firestore.collection('clients').doc(normalizedPhone).get();

      if (!doc.exists) {
        throw Exception('Compte introuvable.');
      }

      final data = doc.data()!;
      final storedPinHash = data['pinHash'] as String?;
      final oldPin = data['pin'] as String?;

      bool pinValid = false;
      if (storedPinHash != null) {
        pinValid = storedPinHash == pinHash;
      } else if (oldPin != null) {
        pinValid = oldPin == pin;
        if (pinValid) {
          // Migration auto vers pinHash
          await _firestore.collection('clients').doc(normalizedPhone).update({
            'pinHash': pinHash,
            'pin': FieldValue.delete(),
          });
        }
      }

      if (!pinValid) throw Exception('Mot de passe incorrect.');

      final client = Client.fromFirestore(doc);
      if (client.isBlocked) {
        throw Exception(
          client.blockMessage ??
              'Votre compte est suspendu. Contactez Dréba pour le débloquer.',
        );
      }

      return client;
    } catch (e) {
      throw Exception(e.toString().replaceAll('Exception: ', ''));
    }
  }

  /// Vérifie si un compte client existe pour ce numéro (8 chiffres).
  Future<bool> clientPhoneAccountExists(String phone) async {
    try {
      await _ensureAuthenticated();
      final normalizedPhone = normalizePhone(phone);
      if (normalizedPhone.length != 8) return false;
      final doc =
          await _firestore.collection('clients').doc(normalizedPhone).get();
      return doc.exists;
    } catch (_) {
      return false;
    }
  }

  // Client Register
  Future<Client> registerClient({
    required String phone,
    required String pin,
    required String firstName,
    required String lastName,
    String? email,
    bool phoneVerified = false,
  }) async {
    try {
      await _ensureAuthenticated();
      final normalizedPhone = normalizePhone(phone);
      final pinHash = hashPin(pin);

      // Vérification anti-double compte : vérifier si téléphone existe déjà comme client
      final existingClientDoc =
          await _firestore.collection('clients').doc(normalizedPhone).get();
      if (existingClientDoc.exists) {
        throw Exception(
            'Ce numéro de téléphone est déjà utilisé. Connectez-vous avec votre mot de passe.');
      }

      // Vérification croisée : vérifier si téléphone existe comme chauffeur
      final existingDriverQuery = await _firestore
          .collection('drivers')
          .where('phone', isEqualTo: normalizedPhone)
          .limit(1)
          .get();
      if (existingDriverQuery.docs.isNotEmpty) {
        throw Exception(
            'Ce numéro de téléphone est déjà utilisé comme compte chauffeur. Un numéro ne peut pas être utilisé pour les deux types de comptes.');
      }

      final client = Client(
        clientId: normalizedPhone,
        phone: normalizedPhone,
        firstName: firstName,
        lastName: lastName,
        email: email,
        pinHash: pinHash,
        createdAt: DateTime.now(),
      );

      await _firestore.collection('clients').doc(normalizedPhone).set({
        ...client.toFirestore(),
        if (phoneVerified) ...{
          'phoneVerified': true,
          'phoneVerifiedAt': FieldValue.serverTimestamp(),
        },
      });
      return client;
    } catch (e) {
      throw Exception('Erreur d\'inscription: $e');
    }
  }

  // Driver Login
  Future<Driver?> loginDriver(String phone, String pin) async {
    try {
      await _ensureAuthenticated();
      final normalizedPhone = normalizePhone(phone);

      final querySnapshot = await _firestore
          .collection('drivers')
          .where('phone', isEqualTo: normalizedPhone)
          .limit(1)
          .get();

      if (querySnapshot.docs.isEmpty) {
        throw Exception('Chauffeur non trouvé.');
      }

      final doc = querySnapshot.docs.first;
      final data = doc.data();
      final driver = Driver.fromFirestore(doc);

      if (driver.isBlocked) throw Exception('Votre compte est bloqué.');

      final pinHash = hashPin(pin);
      final storedPinHash = data['pinHash'] as String?;
      final oldPin = data['pin'] as String?;
      var pinValid = false;
      if (storedPinHash != null) {
        pinValid = storedPinHash == pinHash;
      } else if (oldPin != null) {
        pinValid = oldPin == pin;
        if (pinValid) {
          await doc.reference.update({
            'pinHash': pinHash,
            'pin': FieldValue.delete(),
          });
        }
      }
      if (!pinValid) throw Exception('Code PIN incorrect.');

      return driver;
    } catch (e) {
      throw Exception(e.toString().replaceAll('Exception: ', ''));
    }
  }

  // Driver Register
  Future<Driver> registerDriver({
    required String phone,
    required String firstName,
    required String lastName,
    String? email,
    String? license,
    String? plate,
    String? serviceType,
  }) async {
    try {
      await _ensureAuthenticated();
      final normalizedPhone = normalizePhone(phone);

      // Un même numéro ne peut pas être chauffeur et client
      final existingClientDoc =
          await _firestore.collection('clients').doc(normalizedPhone).get();
      if (existingClientDoc.exists) {
        throw Exception(
            'Ce numéro est déjà inscrit comme client. Un compte ne peut pas être à la fois chauffeur et client.');
      }
      final existingDriverByPhone = await _firestore
          .collection('drivers')
          .where('phone', isEqualTo: normalizedPhone)
          .limit(1)
          .get();
      if (existingDriverByPhone.docs.isNotEmpty) {
        throw Exception(
            'Ce numéro est déjà utilisé comme compte chauffeur. Connectez-vous avec votre code PIN.');
      }

      final driverId = normalizedPhone;

      final driver = Driver(
        driverId: driverId,
        phone: normalizedPhone,
        firstName: firstName,
        lastName: lastName,
        email: email,
        license: license,
        plate: plate,
        status: 'pending',
        serviceType: serviceType,
        createdAt: DateTime.now(),
      );

      await _firestore
          .collection('drivers')
          .doc(driverId)
          .set(driver.toFirestore());
      return driver;
    } catch (e) {
      throw Exception('Erreur d\'inscription: $e');
    }
  }

  // ---------- Phone Auth (SMS) ----------

  /// Session web (ConfirmationResult) partagée entre instances du service.
  static ConfirmationResult? _webConfirmationResult;

  static void _clearWebPhoneSession() {
    _webConfirmationResult = null;
  }

  /// Envoie un code SMS sur le numéro (E.164). Retourne verificationId ou autoCredential si auto-vérif.
  Future<PhoneOtpResult> sendPhoneOtp(
    String phone, {
    int? forceResendingToken,
  }) async {
    final e164 = phoneToE164(phone);
    if (!e164.startsWith('+227') || e164.length != 12) {
      throw Exception('Numéro invalide. Utilisez 8 chiffres (ex: 87776776).');
    }

    if (kIsWeb) {
      return _sendPhoneOtpWeb(e164);
    }

    final completer = Completer<PhoneOtpResult>();
    String? verificationId;

    await _auth.verifyPhoneNumber(
      phoneNumber: e164,
      forceResendingToken: forceResendingToken,
      verificationCompleted: (PhoneAuthCredential cred) {
        if (!completer.isCompleted) {
          completer.complete(PhoneOtpResult(autoCredential: cred));
        }
      },
      verificationFailed: (FirebaseAuthException e) {
        if (!completer.isCompleted) {
          final msg = _userFriendlyAuthErrorMessage(e.message ?? e.code, e.code);
          completer.completeError(Exception(msg));
        }
      },
      codeSent: (String vid, int? resendToken) {
        verificationId = vid;
        if (!completer.isCompleted) {
          completer.complete(PhoneOtpResult(
            verificationId: vid,
            resendToken: resendToken,
          ));
        }
      },
      codeAutoRetrievalTimeout: (String vid) {
        verificationId ??= vid;
      },
      timeout: const Duration(seconds: 120),
    );

    return completer.future;
  }

  /// Web : Firebase exige reCAPTCHA via [signInWithPhoneNumber].
  Future<PhoneOtpResult> _sendPhoneOtpWeb(String e164) async {
    _clearWebPhoneSession();

    try {
      // reCAPTCHA invisible géré par le SDK (modal si nécessaire).
      final confirmation = await _auth.signInWithPhoneNumber(e164);
      _webConfirmationResult = confirmation;
      return PhoneOtpResult(verificationId: confirmation.verificationId);
    } on FirebaseAuthException catch (e) {
      _clearWebPhoneSession();
      throw Exception(_userFriendlyAuthErrorMessage(e.message ?? e.code, e.code));
    } catch (e) {
      _clearWebPhoneSession();
      rethrow;
    }
  }

  /// Connexion avec le code SMS reçu. Après succès, utiliser getClientAfterPhoneAuth / getDriverAfterPhoneAuth.
  Future<void> signInWithPhoneSms(String verificationId, String smsCode) async {
    final code = smsCode.trim();
    if (code.isEmpty || code.length < 4) {
      throw Exception('Veuillez entrer le code de vérification reçu par SMS.');
    }

    if (kIsWeb && _webConfirmationResult != null) {
      try {
        await _webConfirmationResult!.confirm(code);
        _clearWebPhoneSession();
        final user = _auth.currentUser;
        if (user != null && user.phoneNumber == null) {
          await user.reload();
        }
        return;
      } on FirebaseAuthException catch (e) {
        switch (e.code) {
          case 'invalid-verification-code':
            throw Exception(
                'Code incorrect ou expiré. Vérifiez le code reçu et réessayez.');
          case 'session-expired':
          case 'expired-action-code':
            throw Exception('Le code a expiré. Demandez un nouveau code.');
          default:
            throw Exception(
                _userFriendlyAuthErrorMessage(e.message ?? e.code, e.code));
        }
      }
    }

    final cred = PhoneAuthProvider.credential(
      verificationId: verificationId,
      smsCode: code,
    );
    try {
      await _auth.signInWithCredential(cred);
      final user = _auth.currentUser;
      if (user != null && user.phoneNumber == null) {
        await user.reload();
      }
    } on FirebaseAuthException catch (e) {
      switch (e.code) {
        case 'invalid-verification-code':
          throw Exception(
              'Code incorrect ou expiré. Vérifiez le code reçu et réessayez.');
        case 'session-expired':
        case 'expired-action-code':
          throw Exception('Le code a expiré. Demandez un nouveau code.');
        default:
          throw Exception(_userFriendlyAuthErrorMessage(e.message ?? e.code, e.code));
      }
    }
  }

  /// Message utilisateur pour erreurs Play Integrity / reCAPTCHA / app identifier (SMS et Google).
  static String _userFriendlyAuthErrorMessage(String message, [String? code]) {
    final lower = message.toLowerCase();
    final normalizedCode = (code ?? '').toLowerCase();

    if (normalizedCode == 'captcha-check-failed' ||
        normalizedCode == 'auth/invalid-app-credential' ||
        lower.contains('captcha-check-failed')) {
      return 'Vérification de sécurité (reCAPTCHA) échouée. Réessayez et cochez « Je ne suis pas un robot ».';
    }
    if (normalizedCode == 'auth/unauthorized-domain' ||
        lower.contains('unauthorized domain')) {
      return 'Ce site n\'est pas autorisé pour l\'envoi de SMS. '
          'Ajoutez le domaine dans Firebase Console → Authentication → Domaines autorisés.';
    }
    if (lower.contains('app identifier') ||
        lower.contains('play integrity') ||
        lower.contains('recaptcha') ||
        lower.contains('valid app identifier') ||
        lower.contains('api exception: 10') ||
        lower.contains('developer_error') ||
        lower.contains('12500') ||
        lower.contains('sign_in_failed')) {
      return 'Vérification de sécurité échouée. Assurez-vous que l\'application est correctement configurée '
          '(package com.dreba.taxivtc + empreintes SHA-1/SHA-256 de la clé de signature dans Firebase). '
          'Réessayez ou utilisez une autre méthode de connexion.';
    }
    return message;
  }

  /// Connexion avec credential (ex: auto-vérification). Utiliser après sendPhoneOtp si autoCredential != null.
  Future<void> signInWithPhoneCredential(PhoneAuthCredential cred) async {
    await _auth.signInWithCredential(cred);
  }

  /// Récupère le client correspondant au numéro du Firebase User (après Phone Auth).
  /// Retourne null si nouveau compte (doc inexistant) — ne pas signOut, le flux signup en a besoin.
  Future<Client?> getClientAfterPhoneAuth() async {
    var user = _auth.currentUser;
    if (user == null) return null;
    if (user.phoneNumber == null) {
      await user.reload();
      user = _auth.currentUser;
      if (user?.phoneNumber == null) return null;
    }
    final phone = normalizePhone(user!.phoneNumber!);
    if (phone.length != 8) return null;
    final doc = await _firestore.collection('clients').doc(phone).get();
    if (!doc.exists) {
      return null;
    }
    final client = Client.fromFirestore(doc);
    try {
      await _firestore.collection('clients').doc(phone).set(
        {
          'firebaseUid': user.uid,
          'updatedAt': FieldValue.serverTimestamp(),
        },
        SetOptions(merge: true),
      );
    } catch (_) {
      // Ne pas bloquer la connexion si la mise à jour uid échoue (ex. web Firestore instable).
    }
    return client;
  }

  /// Récupère le chauffeur correspondant au numéro du Firebase User (après Phone Auth).
  /// Retourne null si nouveau compte (doc inexistant) — ne pas signOut, le flux signup en a besoin.
  Future<Driver?> getDriverAfterPhoneAuth() async {
    var user = _auth.currentUser;
    if (user == null) return null;
    if (user.phoneNumber == null) {
      await user.reload();
      user = _auth.currentUser;
      if (user?.phoneNumber == null) return null;
    }
    final phone = normalizePhone(user!.phoneNumber!);
    if (phone.length != 8) return null;
    final snap = await _firestore
        .collection('drivers')
        .where('phone', isEqualTo: phone)
        .limit(1)
        .get();
    if (snap.docs.isEmpty) {
      return null;
    }
    final driver = Driver.fromFirestore(snap.docs.first);
    if (driver.isBlocked) {
      await _auth.signOut();
      return null;
    }
    await snap.docs.first.reference.update({
      'firebaseUid': user.uid,
      'updatedAt': FieldValue.serverTimestamp(),
    });
    return driver;
  }

  // ---------- Google Sign-In ----------

  /// Connexion avec Google. Retourne (client, driver) : un des deux peut être non null selon le compte lié.
  Future<({Client? client, Driver? driver})> signInWithGoogle() async {
    try {
      if (kIsWeb) {
        final provider = GoogleAuthProvider();
        provider.addScope('email');
        provider.addScope('profile');
        await _auth.signInWithPopup(provider);
        return _lookupLinkedOAuthAccounts();
      }

      await _ensureGoogleSignInInit();
      GoogleSignInAccount googleUser;
      try {
        googleUser = await GoogleSignIn.instance.authenticate();
      } on GoogleSignInException catch (e) {
        final description = e.description?.trim() ?? '';
        final rawError = description.isNotEmpty
            ? '${e.code}: $description'
            : e.code.toString();
        final friendly = _userFriendlyAuthErrorMessage(rawError);
        if (e.code == GoogleSignInExceptionCode.canceled &&
            friendly == rawError) {
          throw Exception('Connexion Google annulée.');
        }
        if (friendly != rawError) {
          throw Exception(friendly);
        }
        throw Exception(
          description.isNotEmpty ? description : 'Erreur de connexion Google.',
        );
      }
      final googleAuth = googleUser.authentication;
      final idToken = googleAuth.idToken;
      if (idToken == null || idToken.isEmpty) {
        await _auth.signOut();
        try {
          await GoogleSignIn.instance.signOut();
        } catch (_) {}
        throw Exception(
          'Impossible d\'obtenir les informations de connexion Google. '
          'Réessayez ou utilisez la connexion par numéro.',
        );
      }
      final cred = GoogleAuthProvider.credential(
        accessToken: null,
        idToken: idToken,
      );
      await _auth.signInWithCredential(cred);
      return _lookupLinkedOAuthAccounts();
    } catch (e) {
      debugPrint('signInWithGoogle error: $e');
      await _auth.signOut();
      try {
        await GoogleSignIn.instance.signOut();
      } catch (_) {}
      final msg = e is Exception
          ? e.toString().replaceFirst('Exception: ', '')
          : e.toString();
      if (msg.contains('assert') ||
          msg.contains('failed') ||
          msg.contains('AssertionError')) {
        throw Exception(
          'Erreur de connexion Google. Vérifiez votre connexion internet ou réessayez avec un autre compte.',
        );
      }
      final friendly = _userFriendlyAuthErrorMessage(msg);
      if (friendly != msg) throw Exception(friendly);
      rethrow;
    }
  }

  /// Connexion avec Apple (Firebase OAuth). Même résolution compte que Google.
  Future<({Client? client, Driver? driver})> signInWithApple() async {
    try {
      final provider = AppleAuthProvider();
      provider.addScope('email');
      provider.addScope('name');
      await _auth.signInWithProvider(provider);
      return _lookupLinkedOAuthAccounts();
    } catch (e) {
      debugPrint('signInWithApple error: $e');
      await _auth.signOut();
      final msg = e is Exception
          ? e.toString().replaceFirst('Exception: ', '')
          : e.toString();
      final friendly = _userFriendlyAuthErrorMessage(msg);
      if (friendly != msg) throw Exception(friendly);
      rethrow;
    }
  }

  Future<({Client? client, Driver? driver})> _lookupLinkedOAuthAccounts() async {
      final user = _auth.currentUser;
      if (user == null) {
        throw Exception('Connexion échouée. Réessayez.');
      }
      final email = user.email;
      final uid = user.uid;

      Client? client;
      Driver? driver;
      try {
        final clientByUid = await _firestore
            .collection('clients')
            .where('firebaseUid', isEqualTo: uid)
            .limit(1)
            .get();
        if (clientByUid.docs.isNotEmpty) {
          client = Client.fromFirestore(clientByUid.docs.first);
        } else if (email != null && email.isNotEmpty) {
          final clientByEmail = await _firestore
              .collection('clients')
              .where('email', isEqualTo: email)
              .limit(1)
              .get();
          if (clientByEmail.docs.isNotEmpty) {
            client = Client.fromFirestore(clientByEmail.docs.first);
            await clientByEmail.docs.first.reference.update({
              'firebaseUid': uid,
              'updatedAt': FieldValue.serverTimestamp(),
            });
          }
        }
      } catch (e) {
        debugPrint('_lookupLinkedOAuthAccounts: client parse error $e');
      }
      try {
        final driverByUid = await _firestore
            .collection('drivers')
            .where('firebaseUid', isEqualTo: uid)
            .limit(1)
            .get();
        if (driverByUid.docs.isNotEmpty) {
          final d = Driver.fromFirestore(driverByUid.docs.first);
          if (!d.isBlocked) driver = d;
        } else if (email != null && email.isNotEmpty) {
          final driverByEmail = await _firestore
              .collection('drivers')
              .where('email', isEqualTo: email)
              .limit(1)
              .get();
          if (driverByEmail.docs.isNotEmpty) {
            final d = Driver.fromFirestore(driverByEmail.docs.first);
            if (!d.isBlocked) {
              driver = d;
              await driverByEmail.docs.first.reference.update({
                'firebaseUid': uid,
                'updatedAt': FieldValue.serverTimestamp(),
              });
            }
          }
        }
      } catch (e) {
        debugPrint('_lookupLinkedOAuthAccounts: driver parse error $e');
      }
      return (client: client, driver: driver);
  }

  /// Déconnexion Google (à appeler avec signOut Firebase pour tout déconnecter).
  Future<void> signOutGoogle() async => await GoogleSignIn.instance.signOut();

  /// Crée un client à partir du compte Google (inscription automatique si inexistant).
  /// Si un client existe déjà avec profil complet, le retourne sans écraser.
  Future<Client> createClientFromGoogleUser() async {
    final user = _auth.currentUser;
    if (user == null) throw Exception('Aucun utilisateur Google connecté.');
    final uid = user.uid;

    // Un même compte Google ne peut pas être client et chauffeur
    final existingDriver =
        await _firestore.collection('drivers').doc(uid).get();
    if (existingDriver.exists) {
      throw Exception(
          'Ce compte Google est déjà inscrit comme chauffeur. Un compte ne peut pas être à la fois chauffeur et client.');
    }

    // Si un client existe déjà avec profil complet, le retourner (évite de redemander la complétion)
    final existingClientDoc =
        await _firestore.collection('clients').doc(uid).get();
    if (existingClientDoc.exists) {
      final existing = Client.fromFirestore(existingClientDoc);
      if (ProfileCompletionHelper.isClientProfileComplete(existing)) {
        return existing;
      }
    }

    final email = user.email ?? '';
    final parts =
        (user.displayName ?? 'Utilisateur').trim().split(RegExp(r'\s+'));
    final firstName = parts.isNotEmpty ? parts.first : 'Utilisateur';
    final lastName = parts.length > 1 ? parts.sublist(1).join(' ') : '';
    final client = Client(
      clientId: uid,
      phone: '00000000',
      firstName: firstName,
      lastName: lastName,
      email: email.isNotEmpty ? email : null,
      pinHash: '',
      firebaseUid: uid,
      createdAt: DateTime.now(),
    );
    await _firestore.collection('clients').doc(uid).set(client.toFirestore());
    return client;
  }

  /// Crée un client à partir de la vérification téléphone (inscription après SMS).
  Future<Client> createClientFromPhoneAuth({
    required String phone,
    required String firstName,
    required String lastName,
    required String pin,
  }) async {
    final user = _auth.currentUser;
    if (user == null || user.phoneNumber == null) {
      throw Exception('Vérifiez d\'abord votre numéro par SMS.');
    }
    final normalizedPhone = normalizePhone(phone);
    if (normalizedPhone.length != 8) throw Exception('Numéro invalide.');

    // Un même numéro ne peut pas être client et chauffeur
    final existingDriverByPhone = await _firestore
        .collection('drivers')
        .where('phone', isEqualTo: normalizedPhone)
        .limit(1)
        .get();
    if (existingDriverByPhone.docs.isNotEmpty) {
      throw Exception(
          'Ce numéro est déjà inscrit comme chauffeur. Un compte ne peut pas être à la fois chauffeur et client.');
    }
    final existingDriverById =
        await _firestore.collection('drivers').doc(normalizedPhone).get();
    if (existingDriverById.exists) {
      throw Exception(
          'Ce numéro est déjà inscrit comme chauffeur. Un compte ne peut pas être à la fois chauffeur et client.');
    }

    final pinHash = hashPin(pin);
    final client = Client(
      clientId: normalizedPhone,
      phone: normalizedPhone,
      firstName: firstName.trim(),
      lastName: lastName.trim(),
      pinHash: pinHash,
      firebaseUid: user.uid,
      createdAt: DateTime.now(),
    );
    await _firestore
        .collection('clients')
        .doc(normalizedPhone)
        .set(client.toFirestore());
    return client;
  }

  /// Crée un chauffeur à partir du compte Google (inscription automatique si inexistant).
  Future<Driver> createDriverFromGoogleUser() async {
    final user = _auth.currentUser;
    if (user == null) throw Exception('Aucun utilisateur Google connecté.');
    final uid = user.uid;

    // Un même compte Google ne peut pas être chauffeur et client
    final existingClient =
        await _firestore.collection('clients').doc(uid).get();
    if (existingClient.exists) {
      throw Exception(
          'Ce compte Google est déjà inscrit comme client. Un compte ne peut pas être à la fois chauffeur et client.');
    }

    final email = user.email ?? '';
    final parts =
        (user.displayName ?? 'Chauffeur').trim().split(RegExp(r'\s+'));
    final firstName = parts.isNotEmpty ? parts.first : 'Chauffeur';
    final lastName = parts.length > 1 ? parts.sublist(1).join(' ') : '';
    final driver = Driver(
      driverId: uid,
      phone: '00000000',
      firstName: firstName,
      lastName: lastName,
      email: email.isNotEmpty ? email : null,
      status: 'pending',
      createdAt: DateTime.now(),
    );
    await _firestore.collection('drivers').doc(uid).set(driver.toFirestore());
    return driver;
  }

  /// Crée un chauffeur à partir de la vérification téléphone (inscription après SMS).
  Future<Driver> createDriverFromPhoneAuth({
    required String phone,
    required String firstName,
    required String lastName,
  }) async {
    final user = _auth.currentUser;
    if (user == null || user.phoneNumber == null) {
      throw Exception('Vérifiez d\'abord votre numéro par SMS.');
    }
    final normalizedPhone = normalizePhone(phone);
    if (normalizedPhone.length != 8) throw Exception('Numéro invalide.');

    // Un même numéro ne peut pas être chauffeur et client
    final existingClientDoc =
        await _firestore.collection('clients').doc(normalizedPhone).get();
    if (existingClientDoc.exists) {
      throw Exception(
          'Ce numéro est déjà inscrit comme client. Un compte ne peut pas être à la fois chauffeur et client.');
    }

    final driver = Driver(
      driverId: normalizedPhone,
      phone: normalizedPhone,
      firstName: firstName.trim(),
      lastName: lastName.trim(),
      status: 'pending',
      firebaseUid: user.uid,
      createdAt: DateTime.now(),
    );
    await _firestore
        .collection('drivers')
        .doc(normalizedPhone)
        .set(driver.toFirestore());
    return driver;
  }

  // ---------- Email / Mot de passe ----------

  /// Connexion email + mot de passe. Retourne (client, driver) selon le compte lié.
  Future<({Client? client, Driver? driver})> signInWithEmailPassword(
      String email, String password) async {
    try {
      final cred = await _auth.signInWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
      final user = cred.user;
      if (user == null) {
        throw Exception('Connexion échouée. Réessayez.');
      }
      final uid = user.uid;

      Client? client;
      Driver? driver;
      try {
        final clientSnap = await _firestore
            .collection('clients')
            .where('firebaseUid', isEqualTo: uid)
            .limit(1)
            .get();
        if (clientSnap.docs.isNotEmpty) {
          client = Client.fromFirestore(clientSnap.docs.first);
        } else {
          final byEmail = await _firestore
              .collection('clients')
              .where('email', isEqualTo: email.trim())
              .limit(1)
              .get();
          if (byEmail.docs.isNotEmpty) {
            client = Client.fromFirestore(byEmail.docs.first);
            await byEmail.docs.first.reference.update({
              'firebaseUid': uid,
              'updatedAt': FieldValue.serverTimestamp(),
            });
          }
        }
      } catch (e) {
        debugPrint('signInWithEmailPassword: client parse error $e');
      }
      try {
        final driverSnap = await _firestore
            .collection('drivers')
            .where('firebaseUid', isEqualTo: uid)
            .limit(1)
            .get();
        if (driverSnap.docs.isNotEmpty) {
          final d = Driver.fromFirestore(driverSnap.docs.first);
          if (!d.isBlocked) driver = d;
        } else {
          final byEmail = await _firestore
              .collection('drivers')
              .where('email', isEqualTo: email.trim())
              .limit(1)
              .get();
          if (byEmail.docs.isNotEmpty) {
            final d = Driver.fromFirestore(byEmail.docs.first);
            if (!d.isBlocked) {
              driver = d;
              await byEmail.docs.first.reference.update({
                'firebaseUid': uid,
                'updatedAt': FieldValue.serverTimestamp(),
              });
            }
          }
        }
      } catch (e) {
        debugPrint('signInWithEmailPassword: driver parse error $e');
      }
      return (client: client, driver: driver);
    } catch (e) {
      debugPrint('signInWithEmailPassword error: $e');
      final msg = e is Exception
          ? e.toString().replaceFirst('Exception: ', '')
          : e.toString();
      if (msg.contains('assert') ||
          msg.contains('failed') ||
          msg.contains('AssertionError') ||
          msg.contains('clientId') ||
          msg.contains('driverId')) {
        throw Exception(
          'Erreur de connexion. Vérifiez votre email et mot de passe, ou réessayez plus tard.',
        );
      }
      rethrow;
    }
  }

  /// Envoie un email de réinitialisation de mot de passe (Firebase).
  Future<void> sendPasswordResetEmail(String email) async {
    await _auth.sendPasswordResetEmail(email: email.trim());
  }

  /// Réinitialise le PIN après vérification par SMS (optionnel, méthode alternative à l'appel Dréba).
  /// Vérifie le code SMS, récupère le numéro, met à jour le pinHash Firestore, puis signe out.
  Future<void> resetPinViaSms({
    required String verificationId,
    required String smsCode,
    required String newPin,
    required bool isClient,
  }) async {
    await signInWithPhoneSms(verificationId, smsCode);
    final user = _auth.currentUser;
    if (user?.phoneNumber == null) {
      await _auth.signOut();
      throw Exception('Numéro introuvable.');
    }
    final phone = normalizePhone(user!.phoneNumber!);
    if (phone.length != 8) {
      await _auth.signOut();
      throw Exception('Numéro invalide.');
    }
    final pinHash = hashPin(newPin);
    if (isClient) {
      final doc = await _firestore.collection('clients').doc(phone).get();
      if (!doc.exists) {
        await _auth.signOut();
        throw Exception('Compte client introuvable.');
      }
      await _firestore.collection('clients').doc(phone).update({
        'pinHash': pinHash,
        'pin': FieldValue.delete(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    } else {
      final snap = await _firestore
          .collection('drivers')
          .where('phone', isEqualTo: phone)
          .limit(1)
          .get();
      if (snap.docs.isEmpty) {
        await _auth.signOut();
        throw Exception('Compte chauffeur introuvable.');
      }
      await snap.docs.first.reference.update({
        'pinHash': pinHash,
        'pin': FieldValue.delete(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    }
    await _auth.signOut();
  }

  /// Met à jour le PIN pour l'utilisateur actuellement connecté par téléphone (ex: après auto-vérification SMS).
  Future<void> updatePinForSignedInPhoneUser({
    required String newPin,
    required bool isClient,
  }) async {
    final user = _auth.currentUser;
    if (user?.phoneNumber == null) throw Exception('Numéro introuvable.');
    final phone = normalizePhone(user!.phoneNumber!);
    if (phone.length != 8) throw Exception('Numéro invalide.');
    final pinHash = hashPin(newPin);
    if (isClient) {
      final doc = await _firestore.collection('clients').doc(phone).get();
      if (!doc.exists) throw Exception('Compte client introuvable.');
      await _firestore.collection('clients').doc(phone).update({
        'pinHash': pinHash,
        'pin': FieldValue.delete(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    } else {
      final snap = await _firestore
          .collection('drivers')
          .where('phone', isEqualTo: phone)
          .limit(1)
          .get();
      if (snap.docs.isEmpty) throw Exception('Compte chauffeur introuvable.');
      await snap.docs.first.reference.update({
        'pinHash': pinHash,
        'pin': FieldValue.delete(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    }
    await _auth.signOut();
  }

  /// Indique si l'utilisateur courant utilise l'authentification email (Firebase).
  bool get isEmailUser {
    final user = _auth.currentUser;
    if (user == null || user.isAnonymous) return false;
    return user.providerData.any((p) => p.providerId == 'password');
  }

  /// Change le mot de passe Firebase (nécessite réauthentification avec l'ancien mot de passe).
  Future<void> changeFirebasePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    final user = _auth.currentUser;
    if (user?.email == null) throw Exception('Compte email introuvable.');
    final cred = EmailAuthProvider.credential(
      email: user!.email!,
      password: currentPassword,
    );
    await user.reauthenticateWithCredential(cred);
    await user.updatePassword(newPassword);
  }

  /// Crée un client à partir du compte email (inscription).
  Future<Client> createClientFromEmailUser({
    required String email,
    required String firstName,
    required String lastName,
  }) async {
    final user = _auth.currentUser;
    if (user == null) throw Exception('Aucun utilisateur connecté.');
    final uid = user.uid;

    // Un même compte email ne peut pas être client et chauffeur
    final existingDriver =
        await _firestore.collection('drivers').doc(uid).get();
    if (existingDriver.exists) {
      throw Exception(
          'Ce compte est déjà inscrit comme chauffeur. Un compte ne peut pas être à la fois chauffeur et client.');
    }

    final client = Client(
      clientId: uid,
      phone: '00000000',
      firstName: firstName.trim(),
      lastName: lastName.trim(),
      email: email.trim(),
      pinHash: '',
      firebaseUid: uid,
      createdAt: DateTime.now(),
    );
    await _firestore.collection('clients').doc(uid).set(client.toFirestore());
    return client;
  }

  /// Crée un chauffeur à partir du compte email (inscription).
  Future<Driver> createDriverFromEmailUser({
    required String email,
    required String firstName,
    required String lastName,
  }) async {
    final user = _auth.currentUser;
    if (user == null) throw Exception('Aucun utilisateur connecté.');
    final uid = user.uid;

    // Un même compte email ne peut pas être chauffeur et client
    final existingClient =
        await _firestore.collection('clients').doc(uid).get();
    if (existingClient.exists) {
      throw Exception(
          'Ce compte est déjà inscrit comme client. Un compte ne peut pas être à la fois chauffeur et client.');
    }

    final driver = Driver(
      driverId: uid,
      phone: '00000000',
      firstName: firstName.trim(),
      lastName: lastName.trim(),
      email: email.trim(),
      status: 'pending',
      firebaseUid: uid,
      createdAt: DateTime.now(),
    );
    await _firestore.collection('drivers').doc(uid).set(driver.toFirestore());
    return driver;
  }

  /// Création d'un compte Firebase (email + mot de passe). Ensuite lier au compte client/chauffeur existant via linkFirebaseUserToClient/Driver.
  Future<User> registerWithEmailPassword(
      String email, String password, String displayName) async {
    final cred = await _auth.createUserWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );
    if (cred.user == null) throw Exception('Création de compte échouée.');
    if (displayName.trim().isNotEmpty) {
      await cred.user!.updateDisplayName(displayName.trim());
    }
    return cred.user!;
  }

  /// Lie l'utilisateur Firebase courant à un compte client (vérification par téléphone + PIN).
  Future<Client> linkFirebaseUserToClient(String phone, String pin) async {
    final user = _auth.currentUser;
    if (user == null) throw Exception('Aucun utilisateur connecté.');
    final normalizedPhone = normalizePhone(phone);
    if (normalizedPhone.length != 8) throw Exception('Numéro invalide.');
    final pinHash = hashPin(pin);
    final doc =
        await _firestore.collection('clients').doc(normalizedPhone).get();
    if (!doc.exists) throw Exception('Compte client introuvable.');
    final data = doc.data()!;
    final storedHash = data['pinHash'] as String?;
    final oldPin = data['pin'] as String?;
    bool ok = storedHash == pinHash || (oldPin != null && oldPin == pin);
    if (!ok) throw Exception('Code PIN incorrect.');
    await _firestore.collection('clients').doc(normalizedPhone).update({
      'firebaseUid': user.uid,
      'updatedAt': FieldValue.serverTimestamp(),
    });
    return Client.fromFirestore(doc);
  }

  /// Lie l'utilisateur Firebase courant à un compte chauffeur (téléphone uniquement, pas de PIN côté driver).
  Future<Driver> linkFirebaseUserToDriver(String phone) async {
    final user = _auth.currentUser;
    if (user == null) throw Exception('Aucun utilisateur connecté.');
    final normalizedPhone = normalizePhone(phone);
    if (normalizedPhone.length != 8) throw Exception('Numéro invalide.');
    final snap = await _firestore
        .collection('drivers')
        .where('phone', isEqualTo: normalizedPhone)
        .limit(1)
        .get();
    if (snap.docs.isEmpty) throw Exception('Compte chauffeur introuvable.');
    final driver = Driver.fromFirestore(snap.docs.first);
    if (driver.isBlocked) throw Exception('Ce compte est bloqué.');
    await snap.docs.first.reference.update({
      'firebaseUid': user.uid,
      'updatedAt': FieldValue.serverTimestamp(),
    });
    return driver;
  }

  // ---------- MFA (SMS) ----------

  /// Vérifie si l'utilisateur courant a au moins un facteur MFA enregistré.
  Future<bool> hasMfaEnrolled() async {
    final user = _auth.currentUser;
    if (user == null) return false;
    final factors = await user.multiFactor.getEnrolledFactors();
    return factors.isNotEmpty;
  }

  /// Envoie un SMS pour enrôlement MFA. Retourne le verificationId à passer à enrollMfaSmsWithCode.
  Future<String> sendMfaEnrollmentOtp(String phoneNumber) async {
    final user = _auth.currentUser;
    if (user == null) throw Exception('Connectez-vous d\'abord.');
    final e164 = phoneToE164(phoneNumber);
    final completer = Completer<String>();
    await _auth.verifyPhoneNumber(
      phoneNumber: e164,
      verificationCompleted: (_) {},
      verificationFailed: (e) {
        if (!completer.isCompleted) completer.completeError(e);
      },
      codeSent: (verificationId, _) {
        if (!completer.isCompleted) completer.complete(verificationId);
      },
      codeAutoRetrievalTimeout: (_) {},
      timeout: const Duration(seconds: 120),
    );
    return completer.future;
  }

  /// Termine l'enrôlement MFA SMS avec le code reçu (après sendMfaEnrollmentOtp).
  Future<void> enrollMfaSmsWithCode(
      String verificationId, String smsCode) async {
    final user = _auth.currentUser;
    if (user == null) throw Exception('Connectez-vous d\'abord.');
    final cred = PhoneAuthProvider.credential(
      verificationId: verificationId,
      smsCode: smsCode.trim(),
    );
    final assertion = PhoneMultiFactorGenerator.getAssertion(cred);
    await user.multiFactor.enroll(assertion, displayName: null);
  }

  User? getCurrentUser() => _auth.currentUser;
  Future<void> signOut() async {
    _clearWebPhoneSession();
    await GoogleSignIn.instance.signOut();
    await _auth.signOut();
  }
}
