import 'dart:async';
import 'dart:convert';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_auth_platform_interface/firebase_auth_platform_interface.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart' show debugPrint, kIsWeb;
import 'package:crypto/crypto.dart';
import 'package:google_sign_in/google_sign_in.dart';
import '../models/driver_model.dart';
import '../models/client_model.dart';
import '../utils/auth_error_helper.dart';
import '../utils/mfa_required_exception.dart';
import '../utils/profile_completion_helper.dart';
import '../utils/web_oauth_redirect.dart';
import '../utils/web_recaptcha_dom.dart';
import 'account_identity_service.dart';
import 'client_account_guard_service.dart';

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
  final AccountIdentityService _identity = AccountIdentityService();

  static bool _googleSignInInitialized = false;

  /// Client OAuth Web du projet Firebase testvtc-3ba2b (google-services.json, type 3).
  /// `serverClientId` est obligatoire sur Android pour Google Sign-In 7 et Play Integrity.
  static const String _googleWebClientId =
      '586452104652-5r2rrcr4c3ncj8bpj21smg8c6rmb58k7.apps.googleusercontent.com';

  Future<void> _ensureGoogleSignInInit() async {
    if (_googleSignInInitialized) return;
    // Web : `serverClientId` n'est pas supporté (assert google_sign_in_web).
    // Android : `serverClientId` (client OAuth web) est obligatoire.
    if (kIsWeb) {
      await GoogleSignIn.instance.initialize(clientId: _googleWebClientId);
    } else {
      await GoogleSignIn.instance.initialize(
        serverClientId: _googleWebClientId,
      );
    }
    _googleSignInInitialized = true;
  }

  /// L'auth anonyme (utilisée pour lire Firestore) casse Phone Auth / reCAPTCHA.
  Future<void> _signOutAnonymousIfNeeded() async {
    final user = _auth.currentUser;
    if (user == null || !user.isAnonymous) return;
    try {
      await user.delete();
    } catch (_) {
      await _auth.signOut();
    }
  }

  /// Hash du mot de passe local (SHA-256). Ne jamais logger ni persister en clair.
  String hashPin(String pin) {
    final bytes = utf8.encode(pin);
    final digest = sha256.convert(bytes);
    return digest.toString();
  }

  /// Alias explicite pour le mot de passe local (téléphone).
  String hashLocalPassword(String password) => hashPin(password);

  // Normalize phone number (8 chiffres Niger)
  String normalizePhone(String phone) => _identity.normalizePhone(phone);

  /// Format E.164 pour Firebase Phone Auth (Niger: +227).
  String phoneToE164(String phone) => _identity.phoneToE164(phone);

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

      final doc = await _identity.findClientDoc(phone: normalizedPhone);
      if (doc == null) {
        throw Exception(
          'Aucun compte client pour ce numéro. Vérifiez le numéro ou créez un compte.',
        );
      }

      final data = doc.data()!;
      if (_identity.isIncompleteClient(data)) {
        throw Exception(
          'Inscription non terminée pour ce numéro. '
          'Reprenez la création de compte depuis l\'écran d\'inscription.',
        );
      }

      final storedPinHash = data['pinHash'] as String?;
      final oldPin = data['pin'] as String?;

      bool pinValid = false;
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
  /// En cas d'erreur réseau/auth, lève une exception (ne renvoie pas `false`).
  Future<bool> clientPhoneAccountExists(String phone) async {
    await _ensureAuthenticated();
    return _identity.clientPhoneExists(phone);
  }

  /// Vérifie si un compte chauffeur existe pour ce numéro (8 chiffres).
  /// En cas d'erreur réseau/auth, lève une exception (ne renvoie pas `false`).
  Future<bool> driverPhoneAccountExists(String phone) async {
    await _ensureAuthenticated();
    return _identity.driverPhoneExists(phone);
  }

  // Client Register
  Future<Client> registerClient({
    required String phone,
    required String pin,
    required String firstName,
    required String lastName,
    String? email,
    bool phoneVerified = false,
    String? firebaseUid,
  }) async {
    try {
      await _ensureAuthenticated();
      final normalizedPhone = normalizePhone(phone);
      final pinHash = hashPin(pin);

      final existingDoc = await _identity.findClientDoc(phone: normalizedPhone);
      if (existingDoc != null) {
        final data = existingDoc.data() ?? {};
        if (data['phoneVerified'] == true) {
          if (firebaseUid != null) {
            await _identity.linkFirebaseUidToClientDoc(
              ref: existingDoc.reference,
              firebaseUid: firebaseUid,
            );
          }
          throw Exception(
            'Ce numéro est déjà inscrit. Connectez-vous avec votre mot de passe.',
          );
        }
        await existingDoc.reference.set({
          'firstName': firstName,
          'lastName': lastName,
          'phone': normalizedPhone,
          'pinHash': pinHash,
          'pin': FieldValue.delete(),
          if (email != null && email.trim().isNotEmpty) 'email': email.trim(),
          'phoneVerified': true,
          'phoneVerifiedAt': FieldValue.serverTimestamp(),
          'accountStatus': 'active',
          if (firebaseUid != null) 'firebaseUid': firebaseUid,
          'updatedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
        return Client.fromFirestore(await existingDoc.reference.get());
      }

      await _identity.assertPhoneFreeForClientRegistration(normalizedPhone);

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
        'phoneVerified': phoneVerified,
        if (phoneVerified) 'phoneVerifiedAt': FieldValue.serverTimestamp(),
        'accountStatus': 'active',
        if (firebaseUid != null) 'firebaseUid': firebaseUid,
        'cancellationCycleStartedAt': FieldValue.serverTimestamp(),
        'cancellationQuotaRemaining': ClientAccountGuardService.blockThreshold,
      });
      return client;
    } catch (e) {
      final msg = e.toString().replaceAll('Exception: ', '');
      if (msg.startsWith('Erreur d\'inscription:')) rethrow;
      throw Exception(msg.startsWith('Erreur') ? msg : 'Erreur d\'inscription: $msg');
    }
  }

  // Driver Login
  Future<Driver?> loginDriver(String phone, String pin) async {
    try {
      await _ensureAuthenticated();
      final normalizedPhone = normalizePhone(phone);

      final doc = await _identity.findDriverDoc(phone: normalizedPhone);
      if (doc == null) {
        throw Exception(
          'Aucun compte chauffeur pour ce numéro. Inscrivez-vous via « Devenir chauffeur ».',
        );
      }

      final data = doc.data()!;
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
      if (!pinValid) throw Exception('Mot de passe incorrect.');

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

      await _identity.assertPhoneFreeForDriverRegistration(normalizedPhone);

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

  /// Confirmation web pour lier un numéro au compte Google / Apple / email
  /// sans remplacer la session (`linkWithPhoneNumber`, pas `signInWithPhoneNumber`).
  static ConfirmationResult? _webPhoneLinkConfirmation;

  /// Verifier reCAPTCHA web (widget visible dans `#recaptcha-container`).
  static RecaptchaVerifier? _webRecaptchaVerifier;

  static const String _webRecaptchaContainerId = 'recaptcha-container';

  static void _clearWebPhoneSession() {
    _webConfirmationResult = null;
    _webPhoneLinkConfirmation = null;
    _clearWebRecaptchaVerifier();
  }

  static void _clearWebRecaptchaVerifier() {
    try {
      _webRecaptchaVerifier?.clear();
    } catch (_) {}
    _webRecaptchaVerifier = null;
    if (kIsWeb) {
      hideWebRecaptchaContainer(_webRecaptchaContainerId);
    }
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
      await _signOutAnonymousIfNeeded();
      return _sendPhoneOtpWeb(e164);
    }

    await _signOutAnonymousIfNeeded();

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
        debugPrint('sendPhoneOtp verificationFailed: ${e.code} ${e.message}');
        if (!completer.isCompleted) {
          final msg = AuthErrorHelper.userFriendlyAuthError(
            e.message ?? e.code,
            e.code,
          );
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
        if (!completer.isCompleted && vid.isNotEmpty) {
          completer.complete(PhoneOtpResult(verificationId: vid));
        }
      },
      timeout: const Duration(seconds: 120),
    );

    try {
      return await completer.future.timeout(const Duration(seconds: 100));
    } on TimeoutException {
      throw Exception(
        'La vérification SMS a pris trop de temps. Vérifiez le réseau et réessayez.',
      );
    }
  }

  /// Web : reCAPTCHA **visible** dans `#recaptcha-container` (évite l'échec
  /// du captcha invisible masqué par le canvas Flutter).
  ///
  /// Ne pas appeler [RecaptchaVerifier.render] avant [signInWithPhoneNumber] :
  /// le SDK rend déjà le widget, un double render casse l'envoi SMS.
  Future<PhoneOtpResult> _sendPhoneOtpWeb(String e164) async {
    _clearWebPhoneSession();
    prepareWebRecaptchaContainer(_webRecaptchaContainerId);

    RecaptchaVerifier? verifier;
    try {
      verifier = RecaptchaVerifier(
        auth: FirebaseAuthPlatform.instance,
        container: _webRecaptchaContainerId,
        size: RecaptchaVerifierSize.normal,
        theme: RecaptchaVerifierTheme.light,
        onError: (FirebaseAuthException e) {
          debugPrint('reCAPTCHA onError: ${e.code} ${e.message}');
        },
        onExpired: () {
          debugPrint('reCAPTCHA expired — demandez un nouveau code');
        },
      );
      _webRecaptchaVerifier = verifier;
      ensureWebRecaptchaContainerOnTop(_webRecaptchaContainerId);

      final confirmation = await _auth
          .signInWithPhoneNumber(e164, verifier)
          .timeout(const Duration(seconds: 120));
      _webConfirmationResult = confirmation;
      hideWebRecaptchaContainer(_webRecaptchaContainerId);
      return PhoneOtpResult(verificationId: confirmation.verificationId);
    } on TimeoutException {
      _clearWebPhoneSession();
      throw Exception(
        'La vérification reCAPTCHA a pris trop de temps. '
        'Cochez « Je ne suis pas un robot » en bas de l\'écran, puis réessayez.',
      );
    } on FirebaseAuthException catch (e) {
      debugPrint(
        'sendPhoneOtp web FirebaseAuthException: ${e.code} ${e.message}',
      );
      _clearWebPhoneSession();
      throw Exception(
        AuthErrorHelper.userFriendlyAuthError(e.message ?? e.code, e.code),
      );
    } catch (e) {
      debugPrint('sendPhoneOtp web error: $e');
      _clearWebPhoneSession();
      throw Exception(
        AuthErrorHelper.fromException(
          e,
          'Vérification reCAPTCHA impossible. Cochez « Je ne suis pas un robot » '
          'en bas de l\'écran, vérifiez que le domaine est autorisé dans Firebase '
          '(Authentication → Domaines autorisés), puis réessayez.',
        ),
      );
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

  static String _userFriendlyAuthErrorMessage(String message, [String? code]) {
    return AuthErrorHelper.userFriendlyAuthError(message, code);
  }

  static bool _googleRedirectConsumed = false;

  Future<void> _googlePluginSignOut() async {
    try {
      await GoogleSignIn.instance.signOut();
    } catch (_) {}
  }

  /// Termine une connexion Google web après `signInWithRedirect` (rechargement de page).
  Future<({Client? client, Driver? driver})?> consumeGoogleRedirectResult() async {
    if (!kIsWeb || _googleRedirectConsumed) return null;
    _googleRedirectConsumed = true;
    try {
      final cred = await _auth.getRedirectResult();
      if (cred.user == null) return null;
      takeGoogleRedirectIntent();
      return await _lookupLinkedOAuthAccounts();
    } on FirebaseAuthException catch (e) {
      debugPrint('consumeGoogleRedirectResult: ${e.code} ${e.message}');
      _throwIfMfaRequired(e);
      if (e.code == 'popup-closed-by-user' ||
          e.code == 'cancelled-popup-request' ||
          e.code == 'null-user') {
        return null;
      }
      throw Exception(
        AuthErrorHelper.userFriendlyAuthError(e.message ?? e.code, e.code),
      );
    }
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
    final doc = await _identity.findClientDoc(phone: phone, firebaseUid: user.uid);
    if (doc == null) {
      return null;
    }
    final client = Client.fromFirestore(doc);
    try {
      await _identity.linkFirebaseUidToClientDoc(
        ref: doc.reference,
        firebaseUid: user.uid,
      );
    } catch (_) {
      // Ne pas bloquer la connexion si la mise à jour uid échoue.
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
    final doc = await _identity.findDriverDoc(phone: phone, firebaseUid: user.uid);
    if (doc == null) {
      return null;
    }
    final driver = Driver.fromFirestore(doc);
    if (driver.isBlocked) {
      await _auth.signOut();
      return null;
    }
    await _identity.linkFirebaseUidToDriverDoc(
      ref: doc.reference,
      firebaseUid: user.uid,
    );
    return driver;
  }

  // ---------- Google Sign-In ----------

  /// Connexion avec Google. Retourne (client, driver) : un des deux peut être non null selon le compte lié.
  Future<({Client? client, Driver? driver})> signInWithGoogle({
    String? webRole,
  }) async {
    try {
      await _signOutAnonymousIfNeeded();
      if (kIsWeb) {
        final pending = await consumeGoogleRedirectResult();
        if (pending != null) return pending;

        final provider = GoogleAuthProvider();
        provider.addScope('email');
        provider.addScope('profile');
        try {
          await _auth.signInWithPopup(provider);
        } on FirebaseAuthException catch (e) {
          debugPrint('signInWithGoogle popup: ${e.code} ${e.message}');
          _throwIfMfaRequired(e);
          if (e.code == 'popup-closed-by-user' ||
              e.code == 'cancelled-popup-request') {
            throw Exception('Connexion Google annulée.');
          }
          final raw = '${e.code} ${e.message ?? ''}';
          final shouldRedirect = e.code == 'popup-blocked' ||
              e.code == 'web-storage-unsupported' ||
              raw.toLowerCase().contains('requested action is invalid') ||
              raw.toLowerCase().contains('unauthorized-domain');
          if (shouldRedirect) {
            if (webRole != null) saveGoogleRedirectIntent(webRole);
            await _auth.signInWithRedirect(provider);
            throw Exception(
              'Redirection Google en cours. Si rien ne se passe, autorisez ce domaine '
              'dans Firebase (Authentication → Authorized domains).',
            );
          }
          throw Exception(
            AuthErrorHelper.userFriendlyAuthError(e.message ?? e.code, e.code),
          );
        }
        return await _lookupLinkedOAuthAccounts();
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
      try {
        await _auth.signInWithCredential(cred);
      } on FirebaseAuthException catch (e) {
        _throwIfMfaRequired(e);
        rethrow;
      }
      return await _lookupLinkedOAuthAccounts();
    } catch (e) {
      debugPrint('signInWithGoogle error: $e');
      _throwIfMfaRequired(e);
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
      await _signOutAnonymousIfNeeded();
      final provider = AppleAuthProvider();
      provider.addScope('email');
      provider.addScope('name');
      if (kIsWeb) {
        try {
          await _auth.signInWithPopup(provider);
        } on FirebaseAuthException catch (e) {
          _throwIfMfaRequired(e);
          if (e.code == 'popup-closed-by-user' ||
              e.code == 'cancelled-popup-request') {
            throw Exception('Connexion Apple annulée.');
          }
          if (e.code == 'popup-blocked') {
            throw Exception(
              'La fenêtre Apple a été bloquée. Autorisez les pop-ups pour ce site, puis réessayez.',
            );
          }
          if (e.code == 'operation-not-allowed') {
            throw Exception(
              'La connexion Apple n\'est pas encore activée. Utilisez Google, e-mail ou le numéro.',
            );
          }
          throw Exception(
            _userFriendlyAuthErrorMessage(e.message ?? e.code, e.code),
          );
        }
      } else {
        await _auth.signInWithProvider(provider);
      }
      return await _lookupLinkedOAuthAccounts();
    } catch (e) {
      debugPrint('signInWithApple error: $e');
      _throwIfMfaRequired(e);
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
        } else {
          final clientByDocId =
              await _firestore.collection('clients').doc(uid).get();
          if (clientByDocId.exists) {
            client = Client.fromFirestore(clientByDocId);
          }
        }
        if (client == null) {
          final phoneNumber = user.phoneNumber;
          if (phoneNumber != null && phoneNumber.trim().isNotEmpty) {
            final phone8 = normalizePhone(phoneNumber);
            if (phone8.length == 8) {
              final byPhone = await _identity.findClientDoc(phone: phone8);
              if (byPhone != null) {
                client = Client.fromFirestore(byPhone);
                await _identity.linkFirebaseUidToClientDoc(
                  ref: byPhone.reference,
                  firebaseUid: uid,
                );
              }
            }
          }
        }
        if (client == null && email != null && email.isNotEmpty) {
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
        } else {
          final driverByDocId =
              await _firestore.collection('drivers').doc(uid).get();
          if (driverByDocId.exists) {
            final d = Driver.fromFirestore(driverByDocId);
            if (!d.isBlocked) driver = d;
          }
        }
        if (driver == null) {
          final phoneNumber = user.phoneNumber;
          if (phoneNumber != null && phoneNumber.trim().isNotEmpty) {
            final phone8 = normalizePhone(phoneNumber);
            if (phone8.length == 8) {
              final byPhone = await _identity.findDriverDoc(phone: phone8);
              if (byPhone != null) {
                final d = Driver.fromFirestore(byPhone);
                if (!d.isBlocked) {
                  driver = d;
                  await _identity.linkFirebaseUidToDriverDoc(
                    ref: byPhone.reference,
                    firebaseUid: uid,
                  );
                }
              }
            }
          }
        }
        if (driver == null && email != null && email.isNotEmpty) {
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

  /// Crée un client à partir du compte OAuth / email courant (Google, Apple, email).
  Future<Client> createClientFromOAuthUser() => createClientFromGoogleUser();

  /// Crée un client à partir du compte Google (inscription automatique si inexistant).
  /// Si un client existe déjà avec profil complet, le retourne sans écraser.
  Future<Client> createClientFromGoogleUser() async {
    final user = _auth.currentUser;
    if (user == null) throw Exception('Aucun utilisateur connecté.');
    final uid = user.uid;

    // Un même compte Google / Apple / email ne peut pas être client et chauffeur
    final existingDriver =
        await _firestore.collection('drivers').doc(uid).get();
    if (existingDriver.exists) {
      throw Exception(
          'Ce compte est déjà inscrit comme chauffeur. Un compte ne peut pas être à la fois chauffeur et client.');
    }
    final driverByUid = await _firestore
        .collection('drivers')
        .where('firebaseUid', isEqualTo: uid)
        .limit(1)
        .get();
    if (driverByUid.docs.isNotEmpty) {
      throw Exception(
          'Ce compte est déjà inscrit comme chauffeur. Un compte ne peut pas être à la fois chauffeur et client.');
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

  /// Création rapide chauffeur désactivée : inscription complète obligatoire (anti-compte fantôme).
  Future<Driver> createDriverFromPhoneAuth({
    required String phone,
    required String firstName,
    required String lastName,
  }) async {
    final existing = await _identity.findDriverDoc(phone: phone);
    if (existing != null) {
      return Driver.fromFirestore(existing);
    }
    throw Exception(
      'Aucun compte chauffeur pour ce numéro. Complétez l\'inscription via « Devenir chauffeur » '
      '(permis, plaque, documents).',
    );
  }

  // ---------- Email / Mot de passe ----------

  /// Connexion email + mot de passe. Retourne (client, driver) selon le compte lié.
  Future<({Client? client, Driver? driver})> signInWithEmailPassword(
      String email, String password) async {
    try {
      await _signOutAnonymousIfNeeded();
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
    } on FirebaseAuthException catch (e) {
      _throwIfMfaRequired(e);
      throw Exception(_emailAuthErrorMessage(e));
    } catch (e) {
      debugPrint('signInWithEmailPassword error: $e');
      _throwIfMfaRequired(e);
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

  /// Création d'un compte Firebase (email + mot de passe). Ensuite lier au compte client/chauffeur existant via linkFirebaseUserToClient/Driver.
  Future<User> registerWithEmailPassword(
      String email, String password, String displayName) async {
    await _signOutAnonymousIfNeeded();
    try {
      final cred = await _auth.createUserWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
      if (cred.user == null) throw Exception('Création de compte échouée.');
      if (displayName.trim().isNotEmpty) {
        await cred.user!.updateDisplayName(displayName.trim());
      }
      return cred.user!;
    } on FirebaseAuthException catch (e) {
      throw Exception(_emailAuthErrorMessage(e));
    }
  }

  static String _emailAuthErrorMessage(FirebaseAuthException e) {
    switch (e.code) {
      case 'email-already-in-use':
        return 'Cet email est déjà utilisé. Connectez-vous.';
      case 'invalid-email':
        return 'Adresse email invalide.';
      case 'weak-password':
        return 'Mot de passe trop faible (6 caractères minimum).';
      case 'user-not-found':
      case 'wrong-password':
      case 'invalid-credential':
      case 'invalid-login-credentials':
        return 'Email ou mot de passe incorrect.';
      case 'user-disabled':
        return 'Ce compte est désactivé. Contactez Dréba.';
      case 'too-many-requests':
        return 'Trop de tentatives. Réessayez dans quelques minutes.';
      case 'network-request-failed':
        return 'Connexion internet indisponible. Réessayez.';
      case 'operation-not-allowed':
        return 'Cette méthode de connexion n\'est pas activée. Utilisez le numéro ou Google.';
      default:
        return _userFriendlyAuthErrorMessage(e.message ?? e.code, e.code);
    }
  }

  /// Lie l'utilisateur Firebase courant à un compte client (vérification par téléphone + PIN).
  Future<Client> linkFirebaseUserToClient(String phone, String pin) async {
    final user = _auth.currentUser;
    if (user == null) throw Exception('Aucun utilisateur connecté.');
    final normalizedPhone = normalizePhone(phone);
    if (normalizedPhone.length != 8) throw Exception('Numéro invalide.');
    final pinHash = hashPin(pin);
    final doc = await _identity.findClientDoc(phone: normalizedPhone);
    if (doc == null) {
      throw Exception('Compte client introuvable pour ce numéro.');
    }
    final data = doc.data()!;
    final storedHash = data['pinHash'] as String?;
    final oldPin = data['pin'] as String?;
    bool ok = storedHash == pinHash || (oldPin != null && oldPin == pin);
    if (!ok) throw Exception('Mot de passe incorrect.');
    await _identity.linkFirebaseUidToClientDoc(
      ref: doc.reference,
      firebaseUid: user.uid,
    );
    await _identity.cleanupAbandonedPlaceholderClientsForUid(user.uid);
    return Client.fromFirestore(await doc.reference.get());
  }

  /// Finalise un profil OAuth : migre clients/{uid} → clients/{phone} pour permettre
  /// connexion par numéro, Google et email sur le même compte.
  Future<String> finalizeOAuthClientWithPhone({
    required String placeholderClientId,
    required String phone8,
    required Map<String, dynamic> profileFields,
  }) async {
    final user = _auth.currentUser;
    if (user == null) throw Exception('Aucun utilisateur connecté.');
    final normalized = normalizePhone(phone8);
    if (normalized.length != 8 || normalized == '00000000') {
      throw Exception('Numéro invalide.');
    }

    final existing = await _identity.findClientDoc(phone: normalized);
    if (existing != null &&
        existing.id != placeholderClientId &&
        existing.id != normalized) {
      throw Exception('Ce numéro de téléphone est déjà utilisé');
    }

    final placeholderRef =
        _firestore.collection('clients').doc(placeholderClientId);
    final placeholderSnap = await placeholderRef.get();
    final baseData = placeholderSnap.exists
        ? Map<String, dynamic>.from(placeholderSnap.data()!)
        : <String, dynamic>{};

    final userEmail = user.email?.trim();
    final merged = <String, dynamic>{
      ...baseData,
      ...profileFields,
      'clientId': normalized,
      'phone': normalized,
      'firebaseUid': user.uid,
      'accountStatus': 'active',
      'updatedAt': FieldValue.serverTimestamp(),
    };
    if (userEmail != null && userEmail.isNotEmpty) {
      merged['email'] = userEmail;
      merged['emailLower'] = userEmail.toLowerCase();
    }

    final phoneRef = _firestore.collection('clients').doc(normalized);
    await phoneRef.set(merged, SetOptions(merge: true));

    if (placeholderClientId != normalized) {
      await _identity.cleanupAbandonedPlaceholderClientsForUid(user.uid);
    }

    return normalized;
  }

  /// Finalise un profil chauffeur OAuth : lie le téléphone et conserve firebaseUid/email.
  Future<String> finalizeOAuthDriverWithPhone({
    required String currentDriverId,
    required String phone8,
    required Map<String, dynamic> profileFields,
  }) async {
    final user = _auth.currentUser;
    if (user == null) throw Exception('Aucun utilisateur connecté.');
    final normalized = normalizePhone(phone8);
    if (normalized.length != 8) throw Exception('Numéro invalide.');

    DocumentSnapshot<Map<String, dynamic>>? target =
        await _identity.findDriverDoc(phone: normalized);
    target ??= await _identity.findDriverDoc(
      driverId: currentDriverId,
      firebaseUid: user.uid,
    );
    target ??= await _identity.findDriverDoc(driverId: currentDriverId);

    if (target == null) {
      throw Exception('Compte chauffeur introuvable.');
    }

    final userEmail = user.email?.trim();
    final merged = <String, dynamic>{
      ...profileFields,
      'phone': normalized,
      'firebaseUid': user.uid,
      'updatedAt': FieldValue.serverTimestamp(),
    };
    if (userEmail != null && userEmail.isNotEmpty) {
      merged['email'] = userEmail.toLowerCase();
    }

    await target.reference.set(merged, SetOptions(merge: true));

    if (currentDriverId == user.uid && currentDriverId != target.id) {
      final placeholder =
          await _firestore.collection('drivers').doc(user.uid).get();
      if (placeholder.exists) {
        await placeholder.reference.delete();
      }
    }

    return target.id;
  }

  /// Met à jour le mot de passe Dreba (Firestore) et Firebase email si applicable.
  Future<void> changeUnifiedAccountPassword({
    required String currentPassword,
    required String newPassword,
    required DocumentReference<Map<String, dynamic>> accountRef,
  }) async {
    final newHash = hashPin(newPassword);
    await accountRef.update({
      'pinHash': newHash,
      'pin': FieldValue.delete(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
    if (isEmailUser) {
      if (newPassword.length < 6) {
        throw Exception(
          'Pour un compte email, le mot de passe doit contenir au moins 6 caractères.',
        );
      }
      await changeFirebasePassword(
        currentPassword: currentPassword,
        newPassword: newPassword,
      );
    }
  }

  /// Lie l'utilisateur Firebase courant à un compte chauffeur (téléphone + mot de passe).
  Future<Driver> linkFirebaseUserToDriver(String phone, String password) async {
    final user = _auth.currentUser;
    if (user == null) throw Exception('Aucun utilisateur connecté.');
    final normalizedPhone = normalizePhone(phone);
    if (normalizedPhone.length != 8) throw Exception('Numéro invalide.');
    final pinHash = hashPin(password);
    final doc = await _identity.findDriverDoc(phone: normalizedPhone);
    if (doc == null) throw Exception('Compte chauffeur introuvable.');
    final data = doc.data()!;
    final storedHash = data['pinHash'] as String?;
    final oldPin = data['pin'] as String?;
    final ok = storedHash == pinHash || (oldPin != null && oldPin == password);
    if (!ok) throw Exception('Mot de passe incorrect.');
    final driver = Driver.fromFirestore(doc);
    if (driver.isBlocked) throw Exception('Ce compte est bloqué.');
    await _identity.linkFirebaseUidToDriverDoc(
      ref: doc.reference,
      firebaseUid: user.uid,
    );
    await _identity.cleanupAbandonedPlaceholderClientsForUid(user.uid);
    return Driver.fromFirestore(await doc.reference.get());
  }

  /// Envoie un SMS pour lier le numéro au compte OAuth / email courant
  /// (sans enrôler le MFA).
  Future<PhoneOtpResult> sendPhoneLinkOtp(String phoneNumber) async {
    final user = _auth.currentUser;
    if (user == null) throw Exception('Connectez-vous d\'abord.');
    final e164 = phoneToE164(phoneNumber);
    if (!e164.startsWith('+227') || e164.length != 12) {
      throw Exception('Numéro invalide. Utilisez 8 chiffres (ex: 87776776).');
    }
    final already = user.phoneNumber;
    if (already != null && normalizePhone(already) == normalizePhone(phoneNumber)) {
      return const PhoneOtpResult();
    }

    if (kIsWeb) {
      return _sendPhoneLinkOtpWeb(user, e164);
    }

    final completer = Completer<PhoneOtpResult>();
    String? verificationId;
    await _auth.verifyPhoneNumber(
      phoneNumber: e164,
      verificationCompleted: (PhoneAuthCredential cred) {
        if (!completer.isCompleted) {
          completer.complete(PhoneOtpResult(autoCredential: cred));
        }
      },
      verificationFailed: (FirebaseAuthException e) {
        if (!completer.isCompleted) {
          completer.completeError(
            Exception(
              AuthErrorHelper.userFriendlyAuthError(e.message ?? e.code, e.code),
            ),
          );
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
        if (!completer.isCompleted && vid.isNotEmpty) {
          completer.complete(PhoneOtpResult(verificationId: vid));
        }
      },
      timeout: const Duration(seconds: 120),
    );
    return completer.future.timeout(
      const Duration(seconds: 100),
      onTimeout: () => throw Exception(
        'La vérification SMS a pris trop de temps. Réessayez.',
      ),
    );
  }

  Future<PhoneOtpResult> _sendPhoneLinkOtpWeb(User user, String e164) async {
    _webPhoneLinkConfirmation = null;
    prepareWebRecaptchaContainer(_webRecaptchaContainerId);
    RecaptchaVerifier? verifier;
    try {
      verifier = RecaptchaVerifier(
        auth: FirebaseAuthPlatform.instance,
        container: _webRecaptchaContainerId,
        size: RecaptchaVerifierSize.normal,
        theme: RecaptchaVerifierTheme.light,
        onError: (FirebaseAuthException e) {
          debugPrint('reCAPTCHA link onError: ${e.code} ${e.message}');
        },
        onExpired: () {
          debugPrint('reCAPTCHA link expired');
        },
      );
      _webRecaptchaVerifier = verifier;
      ensureWebRecaptchaContainerOnTop(_webRecaptchaContainerId);
      final confirmation = await user
          .linkWithPhoneNumber(e164, verifier)
          .timeout(const Duration(seconds: 120));
      _webPhoneLinkConfirmation = confirmation;
      hideWebRecaptchaContainer(_webRecaptchaContainerId);
      return PhoneOtpResult(verificationId: confirmation.verificationId);
    } on TimeoutException {
      _webPhoneLinkConfirmation = null;
      _clearWebRecaptchaVerifier();
      throw Exception(
        'La vérification reCAPTCHA a pris trop de temps. '
        'Cochez « Je ne suis pas un robot » en bas de l\'écran, puis réessayez.',
      );
    } on FirebaseAuthException catch (e) {
      _webPhoneLinkConfirmation = null;
      _clearWebRecaptchaVerifier();
      throw Exception(
        AuthErrorHelper.userFriendlyAuthError(e.message ?? e.code, e.code),
      );
    }
  }

  /// Confirme le SMS et lie le numéro au compte Firebase courant (Google / Apple / email).
  Future<void> linkPhoneToCurrentUser({
    String? verificationId,
    required String smsCode,
    PhoneAuthCredential? autoCredential,
  }) async {
    final user = _auth.currentUser;
    if (user == null) throw Exception('Connectez-vous d\'abord.');
    final code = smsCode.trim();

    try {
      if (autoCredential != null) {
        await user.linkWithCredential(autoCredential);
        return;
      }
      if (kIsWeb && _webPhoneLinkConfirmation != null) {
        await _webPhoneLinkConfirmation!.confirm(code);
        _webPhoneLinkConfirmation = null;
        _clearWebRecaptchaVerifier();
        return;
      }
      if (verificationId == null || verificationId.isEmpty) {
        throw Exception('Demandez d\'abord un code SMS.');
      }
      if (code.length < 4) {
        throw Exception('Veuillez entrer le code de vérification reçu par SMS.');
      }
      final cred = PhoneAuthProvider.credential(
        verificationId: verificationId,
        smsCode: code,
      );
      await user.linkWithCredential(cred);
    } on FirebaseAuthException catch (e) {
      if (e.code == 'provider-already-linked' ||
          e.code == 'credential-already-in-use') {
        final current = user.phoneNumber;
        if (current != null && current.isNotEmpty) return;
      }
      switch (e.code) {
        case 'invalid-verification-code':
          throw Exception(
            'Code incorrect ou expiré. Vérifiez le code reçu et réessayez.',
          );
        case 'credential-already-in-use':
          throw Exception(
            'Ce numéro est déjà lié à un autre compte. '
            'Connectez-vous avec ce numéro ou utilisez un autre.',
          );
        case 'provider-already-linked':
          return;
        default:
          throw Exception(
            AuthErrorHelper.userFriendlyAuthError(e.message ?? e.code, e.code),
          );
      }
    }
  }

  // ---------- MFA (SMS) ----------

  void _throwIfMfaRequired(Object e) {
    if (e is MfaRequiredException) throw e;
    final resolver = _mfaResolverFrom(e);
    if (resolver != null) throw MfaRequiredException(resolver);
    final raw = e.toString().toLowerCase();
    if (raw.contains('multi-factor-auth-required') ||
        raw.contains('second factor is required') ||
        raw.contains('proof of ownership of a second factor')) {
      throw Exception(
        'Une vérification SMS est requise pour ce compte. '
        'Si le code n\'apparaît pas, réessayez la connexion Google.',
      );
    }
  }

  static MultiFactorResolver? _mfaResolverFrom(Object e) {
    if (e is MfaRequiredException) return e.resolver;
    if (e is FirebaseAuthMultiFactorException) return e.resolver;
    if (e is FirebaseAuthException) {
      final code = e.code.toLowerCase();
      if (code == 'multi-factor-auth-required' ||
          code == 'second-factor-required') {
        try {
          final dynamic dyn = e;
          final resolver = dyn.resolver;
          if (resolver is MultiFactorResolver) return resolver;
        } catch (_) {}
      }
    }
    return null;
  }

  PhoneMultiFactorInfo? _phoneHint(MultiFactorResolver resolver) {
    for (final hint in resolver.hints) {
      if (hint is PhoneMultiFactorInfo) return hint;
    }
    return null;
  }

  String maskedMfaHint(MultiFactorResolver resolver) {
    final phone = _phoneHint(resolver)?.phoneNumber;
    if (phone == null || phone.isEmpty) return 'votre numéro enregistré';
    final digits = normalizePhone(phone);
    if (digits.length == 8) {
      return '+227 ${digits.substring(0, 2)} ** ** ${digits.substring(6)}';
    }
    return phone;
  }

  /// Envoie le SMS du 2e facteur pendant une connexion (Google / email).
  Future<String> sendMfaSignInOtp(MultiFactorResolver resolver) async {
    final hint = _phoneHint(resolver);
    if (hint == null) {
      throw Exception(
        'Aucun numéro de vérification n\'est enregistré sur ce compte. '
        'Contactez le support Taxi Dreba.',
      );
    }
    final completer = Completer<String>();
    await _auth.verifyPhoneNumber(
      multiFactorSession: resolver.session,
      multiFactorInfo: hint,
      verificationCompleted: (_) {},
      verificationFailed: (e) {
        if (!completer.isCompleted) {
          completer.completeError(
            Exception(
              AuthErrorHelper.userFriendlyAuthError(e.message ?? e.code, e.code),
            ),
          );
        }
      },
      codeSent: (verificationId, _) {
        if (!completer.isCompleted) completer.complete(verificationId);
      },
      codeAutoRetrievalTimeout: (_) {},
      timeout: const Duration(seconds: 120),
    );
    return completer.future.timeout(
      const Duration(seconds: 100),
      onTimeout: () => throw Exception(
        'La vérification SMS a pris trop de temps. Réessayez.',
      ),
    );
  }

  Future<({Client? client, Driver? driver})> completeMfaSignIn({
    required MultiFactorResolver resolver,
    required String verificationId,
    required String smsCode,
  }) async {
    final cred = PhoneAuthProvider.credential(
      verificationId: verificationId,
      smsCode: smsCode.trim(),
    );
    final assertion = PhoneMultiFactorGenerator.getAssertion(cred);
    await resolver.resolveSignIn(assertion);
    return _lookupLinkedOAuthAccounts();
  }

  /// Vérifie si l'utilisateur courant a au moins un facteur MFA enregistré.
  Future<bool> hasMfaEnrolled() async {
    final user = _auth.currentUser;
    if (user == null) return false;
    final factors = await user.multiFactor.getEnrolledFactors();
    return factors.isNotEmpty;
  }

  Future<String?> enrolledMfaPhoneE164() async {
    final user = _auth.currentUser;
    if (user == null) return null;
    final factors = await user.multiFactor.getEnrolledFactors();
    for (final f in factors) {
      if (f is PhoneMultiFactorInfo && f.phoneNumber.isNotEmpty) {
        return f.phoneNumber;
      }
    }
    return null;
  }

  /// Envoie un SMS pour enrôlement MFA. Retourne le verificationId à passer à enrollMfaSmsWithCode.
  Future<String> sendMfaEnrollmentOtp(String phoneNumber) async {
    final user = _auth.currentUser;
    if (user == null) throw Exception('Connectez-vous d\'abord.');
    final e164 = phoneToE164(phoneNumber);
    final session = await user.multiFactor.getSession();
    final completer = Completer<String>();
    await _auth.verifyPhoneNumber(
      phoneNumber: e164,
      multiFactorSession: session,
      verificationCompleted: (_) {},
      verificationFailed: (e) {
        if (!completer.isCompleted) {
          completer.completeError(
            Exception(
              AuthErrorHelper.userFriendlyAuthError(e.message ?? e.code, e.code),
            ),
          );
        }
      },
      codeSent: (verificationId, _) {
        if (!completer.isCompleted) completer.complete(verificationId);
      },
      codeAutoRetrievalTimeout: (_) {},
      timeout: const Duration(seconds: 120),
    );
    return completer.future.timeout(
      const Duration(seconds: 100),
      onTimeout: () => throw Exception(
        'La vérification SMS a pris trop de temps. Réessayez.',
      ),
    );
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
    final e164 = user.phoneNumber;
    await user.multiFactor.enroll(
      assertion,
      displayName: e164 ?? 'Téléphone principal',
    );
  }

  User? getCurrentUser() => _auth.currentUser;
  Future<void> signOut() async {
    final uid = _auth.currentUser?.uid;
    _clearWebPhoneSession();
    if (uid != null) {
      await _identity.cleanupAbandonedPlaceholderClientsForUid(uid);
    }
    await _googlePluginSignOut();
    await _auth.signOut();
  }
}
