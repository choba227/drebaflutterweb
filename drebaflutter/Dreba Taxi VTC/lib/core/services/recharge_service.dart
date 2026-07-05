import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart' show debugPrint;

import 'recharge_security_service.dart';

/// Service de recharge portefeuille client et chauffeur.
class RechargeService {
  // Montants de recharge autorisés (incluant 1000 et 3000)
  static const List<double> _rechargeAmounts = [
    1000,
    2000,
    3000,
    5000,
    10000,
    20000
  ];

  static const double _minCustomAmount = 500;
  static const double _maxCustomAmount = 500000;

  // Patterns de codes acceptés
  static final List<RegExp> _transactionCodePatterns = [
    // Format NITA - Transfert compte à compte: "MYNITA40F4BE9CD32E3"
    RegExp(r'MYNITA([A-Z0-9]{10,15})', caseSensitive: false),
    // Format NITA avec montant: "MYNITA40F4BE9CD32E3 5000"
    RegExp(r'MYNITA([A-Z0-9]{10,15})\s+(\d+)', caseSensitive: false),
    // Format NITA dans SMS: "Code: MYNITA40F4BE9CD32E3"
    RegExp(r'code[:\s]+MYNITA([A-Z0-9]{10,15})', caseSensitive: false),
    // Format NITA dans SMS avec montant
    RegExp(r'(\d+)\s*FCFA.*?MYNITA([A-Z0-9]{10,15})', caseSensitive: false),
    RegExp(r'MYNITA([A-Z0-9]{10,15}).*?(\d+)\s*FCFA', caseSensitive: false),
    // Format AMANA
    RegExp(r'AMANA([A-Z0-9]{10,15})', caseSensitive: false),
    RegExp(r'AMANATA([A-Z0-9]{10,15})', caseSensitive: false),
    // Format complet: "RECHARGE 5000 TX847392"
    RegExp(r'RECHARGE\s+(\d+)\s+TX(\d+)', caseSensitive: false),
    // Format: "TX847392" ou "tx847392"
    RegExp(r'TX\s*(\d+)', caseSensitive: false),
    // Format: Juste le numéro "847392"
    RegExp(r'^(\d{6,12})$'),
    // Format: "5000 TX847392"
    RegExp(r'(\d+)\s+TX\s*(\d+)', caseSensitive: false),
    // Format: "TX847392 5000"
    RegExp(r'TX\s*(\d+)\s+(\d+)', caseSensitive: false),
    // Format avec tirets
    RegExp(r'TX\s*-?\s*(\d+)', caseSensitive: false),
    RegExp(r'(\d+)\s*-?\s*(\d+)'),
    // Format SMS Orange/Airtel
    RegExp(r'code[:\s]+TX?\s*(\d+)', caseSensitive: false),
    RegExp(r'TX?\s*(\d+)', caseSensitive: false),
    RegExp(r'transaction\s+TX?\s*(\d+).*?(\d+)\s*FCFA', caseSensitive: false),
    // Format Nita/Amana (ancien format)
    RegExp(r'ref[:\s]+(\d+).*?montant[:\s]+(\d+)', caseSensitive: false),
    // Format Dréba code généré: "DRB17689855329506516"
    RegExp(r'DRB([A-Z0-9]{10,25})', caseSensitive: false),
  ];

  // Patterns suspects
  static final List<RegExp> _suspiciousPatterns = [
    RegExp(r'(.)\1{4,}'), // Caractères répétés (ex: AAAAA)
    RegExp(r'^(\d)\1+$'), // Même chiffre répété (ex: 111111)
    RegExp(
        r'^(01234|12345|23456|34567|45678|56789|98765|87654|76543|65432|54321|43210)$'), // Séquences
    RegExp(r'^(ABC|DEF|GHI|JKL|MNO|PQR|STU|VWX|XYZ)',
        caseSensitive: false), // Séquences alphabétiques
  ];

  /// Extrait et normalise un code pré-généré Dréba.
  /// Accepte:
  /// - DREBA-ABCD-EFGH-IJKL
  /// - DREBAABCDEFGHIJKL
  /// - dreba abcd efgh ijkl
  static String? _extractDrebaGeneratedCode(String input) {
    final compact = input.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');
    if (!compact.startsWith('DREBA') || compact.length != 17) {
      return null;
    }

    final payload = compact.substring(5);
    return 'DREBA-${payload.substring(0, 4)}-${payload.substring(4, 8)}-${payload.substring(8, 12)}';
  }

  /// Extrait le code de transaction de n'importe quel format
  static TransactionCodeExtraction? extractTransactionCode(
    String input, [
    double? expectedAmount,
  ]) {
    if (input.isEmpty) return null;

    final cleaned = input.trim().replaceAll(RegExp(r'\s+'), ' ');

    // Priorité aux codes pré-générés admin (DREBA-XXXX-XXXX-XXXX).
    final drebaGeneratedCode = _extractDrebaGeneratedCode(cleaned);
    if (drebaGeneratedCode != null) {
      return TransactionCodeExtraction(
        amount: expectedAmount ?? 0,
        code: drebaGeneratedCode,
        confidence: 0.99,
      );
    }

    final fallbackAmount = expectedAmount ?? 0;

    TransactionCodeExtraction? bestMatch;
    double bestConfidence = 0.0;

    for (final pattern in _transactionCodePatterns) {
      final match = pattern.firstMatch(cleaned);
      if (match != null) {
        double amount = fallbackAmount;
        String? code;
        double confidence = 0.5;

        // Détection des codes NITA (MYNITA + code alphanumérique) - PRIORITÉ
        if (match.group(0)?.toUpperCase().contains('MYNITA') ?? false) {
          if (match.group(1) != null) {
            code = 'MYNITA${match.group(1)!.toUpperCase()}';
            amount = fallbackAmount;
            confidence = 0.95;
          }
          if (match.group(2) != null) {
            final num = double.tryParse(match.group(2)!) ?? 0.0;
            if (_rechargeAmounts.contains(num)) {
              amount = num;
              confidence = 0.98;
            }
          }
        }
        // Détection des codes AMANA
        else if (match.group(0)?.toUpperCase().contains('AMANA') ?? false) {
          if (match.group(1) != null) {
            code = 'AMANA${match.group(1)!.toUpperCase()}';
            amount = fallbackAmount;
            confidence = 0.95;
          }
          if (match.group(2) != null) {
            final num = double.tryParse(match.group(2)!) ?? 0.0;
            if (_rechargeAmounts.contains(num)) {
              amount = num;
              confidence = 0.98;
            }
          }
        }
        // Détection des codes Dréba générés (DRB...)
        else if (match.group(0)?.toUpperCase().startsWith('DRB') ?? false) {
          code = match.group(0)!.toUpperCase().trim();
          amount = fallbackAmount;
          confidence = 0.98;
        }
        // Pattern avec montant et code
        else if (match.group(1) != null && match.group(2) != null) {
          final num1 = double.tryParse(match.group(1)!) ?? 0.0;
          final num2 = double.tryParse(match.group(2)!) ?? 0.0;

          if (_rechargeAmounts.contains(num1) && num2 > 1000) {
            amount = num1;
            code = num2.toInt().toString();
            confidence = 0.9;
          } else if (_rechargeAmounts.contains(num2) && num1 > 1000) {
            amount = num2;
            code = num1.toInt().toString();
            confidence = 0.9;
          } else {
            amount = fallbackAmount;
            code = (num2 > num1 ? num2 : num1).toInt().toString();
            confidence = 0.6;
          }
        } else if (match.group(1) != null) {
          final num = double.tryParse(match.group(1)!) ?? 0.0;
          if (_rechargeAmounts.contains(num)) {
            amount = num;
            code = null;
            confidence = 0.3;
          } else if (num > 1000) {
            amount = fallbackAmount;
            code = num.toInt().toString();
            confidence = 0.8;
          }
        }

        if (code != null && code.length >= 4) {
          if (confidence > bestConfidence) {
            bestMatch = TransactionCodeExtraction(
              amount: amount,
              code: code,
              confidence: confidence,
            );
            bestConfidence = confidence;
          }
        }
      }
    }

    return bestMatch;
  }

  /// Valide la structure d'un code NITA
  static bool validateNITACodeStructure(String code) {
    if (code.isEmpty) return false;

    // Vérifier le préfixe MYNITA
    if (!code.toUpperCase().startsWith('MYNITA')) return false;

    // Vérifier la longueur totale (16-21 caractères)
    if (code.length < 16 || code.length > 21) return false;

    // Vérifier que le code après MYNITA est alphanumérique
    final codePart = code.substring(6);
    if (!RegExp(r'^[A-Z0-9]+$', caseSensitive: false).hasMatch(codePart)) {
      return false;
    }

    // Vérifier qu'il n'y a pas que des zéros ou des caractères répétés
    if (RegExp(r'^[0]+$').hasMatch(codePart) ||
        RegExp(r'(.)\1{5,}').hasMatch(codePart)) {
      return false;
    }

    return true;
  }

  /// Détecte les patterns suspects dans un code
  static SuspiciousPatternResult detectSuspiciousPatterns(String code) {
    final reasons = <String>[];

    for (final pattern in _suspiciousPatterns) {
      if (pattern.hasMatch(code)) {
        reasons.add('Pattern suspect détecté: ${pattern.pattern}');
      }
    }

    if (code.length <= 4 && RegExp(r'^\d+$').hasMatch(code)) {
      reasons.add('Code trop court et uniquement numérique');
    }

    if (RegExp(r'(.)\1{3,}').hasMatch(code)) {
      reasons.add('Trop de caractères répétés');
    }

    return SuspiciousPatternResult(
      suspicious: reasons.isNotEmpty,
      reasons: reasons,
    );
  }

  /// Vérifie si un code est dans la blacklist
  static Future<bool> isCodeBlacklisted(String code) async {
    try {
      final firestore = FirebaseFirestore.instance;
      final blacklistDoc = await firestore
          .collection('securityBlacklist')
          .where('type', isEqualTo: 'code')
          .where('value', isEqualTo: code.toUpperCase())
          .where('active', isEqualTo: true)
          .limit(1)
          .get();

      return blacklistDoc.docs.isNotEmpty;
    } catch (e) {
      debugPrint('Erreur vérification blacklist: $e');
      return false;
    }
  }

  /// Recherche un code pré-généré admin (doc auto-ID, champ `code`).
  static Future<({DocumentReference<Map<String, dynamic>> ref, double amount})?>
      _lookupUnusedPreGeneratedCode(String normalizedCode) async {
    if (!normalizedCode.startsWith('DREBA-')) return null;
    final snap = await FirebaseFirestore.instance
        .collection('rechargeCodes')
        .where('code', isEqualTo: normalizedCode)
        .where('status', whereIn: ['unused', 'available'])
        .limit(1)
        .get();
    if (snap.docs.isEmpty) return null;
    final doc = snap.docs.first;
    final amount = (doc.data()['amount'] as num?)?.toDouble();
    if (amount == null || amount <= 0) return null;
    return (ref: doc.reference, amount: amount);
  }

  /// Traite une recharge client (crédit portefeuille client)
  static Future<RechargeResult> processRechargeForClient({
    required String clientId,
    required String rawInput,
    double? expectedAmount,
    String paymentMethod = 'mobile_money',
  }) async {
    if (clientId.isEmpty || rawInput.isEmpty) {
      return RechargeResult(
        success: false,
        error: 'Paramètres manquants',
      );
    }

    final normalizedInput = rawInput.trim();
    final drebaGeneratedCode = _extractDrebaGeneratedCode(normalizedInput);
    final preGeneratedLookup = drebaGeneratedCode != null
        ? await _lookupUnusedPreGeneratedCode(drebaGeneratedCode)
        : null;

    final extracted = extractTransactionCode(normalizedInput, expectedAmount);
    if (extracted == null || extracted.code == null) {
      return RechargeResult(
        success: false,
        error:
            'Impossible d\'extraire le code de transaction. Vérifiez le code complet.',
      );
    }

    final code = extracted.code!;
    final normalizedCode = code.toUpperCase().replaceAll(RegExp(r'\s+'), '');
    final preGenerated = preGeneratedLookup ??
        await _lookupUnusedPreGeneratedCode(normalizedCode);
    final creditAmount = preGenerated?.amount ??
        (extracted.amount > 0 ? extracted.amount : expectedAmount);

    if (preGenerated == null && normalizedCode.startsWith('DREBA-')) {
      return RechargeResult(
        success: false,
        error: 'Code Dréba invalide ou déjà utilisé.',
      );
    }

    if (creditAmount == null || creditAmount <= 0) {
      return RechargeResult(
        success: false,
        error:
            'Montant introuvable dans le code. Utilisez un code Dréba généré par l\'administration.',
      );
    }

    // Vérifications de sécurité via RechargeSecurityService
    final securityService = RechargeSecurityService();

    // Vérifier unicité du code
    final codeCheck = await securityService.verifyCodeUnique(
      code: code,
      userId: clientId,
      userType: 'client',
    );
    if (codeCheck['unique'] != true) {
      return RechargeResult(
        success: false,
        error: codeCheck['reason'] as String? ??
            codeCheck['error'] as String? ??
            'Ce code a déjà été utilisé.',
      );
    }

    // Vérifier rate limiting (sauf codes pré-générés admin)
    final rateLimitCheck = await securityService.checkRateLimit(
      userId: clientId,
      userType: 'client',
      skipForPreGeneratedCode: preGenerated != null,
    );
    if (rateLimitCheck['allowed'] != true) {
      return RechargeResult(
        success: false,
        error: rateLimitCheck['reason'] as String? ??
            rateLimitCheck['error'] as String? ??
            'Limite de recharges atteinte. Réessayez plus tard.',
      );
    }

    if (await isCodeBlacklisted(code)) {
      return RechargeResult(
        success: false,
        error: 'Ce code a été bloqué. Contactez le support.',
      );
    }

    final suspicious = detectSuspiciousPatterns(code);
    if (preGenerated == null && suspicious.suspicious) {
      return RechargeResult(
        success: false,
        error: 'Code invalide ou suspect.',
      );
    }

    final isNITA = paymentMethod.toLowerCase() == 'nita' ||
        rawInput.toUpperCase().contains('MYNITA');
    final isValidAmount = _rechargeAmounts.contains(creditAmount) ||
        (creditAmount >= _minCustomAmount &&
            creditAmount <= _maxCustomAmount);
    if (preGenerated == null && !isNITA && !isValidAmount) {
      return RechargeResult(
        success: false,
        error:
            'Montant non autorisé. Utilisez un montant entre $_minCustomAmount et $_maxCustomAmount FCFA.',
      );
    }

    try {
      final firestore = FirebaseFirestore.instance;
      final existingTx = await firestore
          .collection('transactions')
          .where('transactionCode', isEqualTo: normalizedCode)
          .where('status', whereIn: ['completed', 'pending'])
          .limit(1)
          .get();

      if (existingTx.docs.isNotEmpty) {
        final data = existingTx.docs[0].data();
        final existingClientId = data['clientId'] as String?;
        if (existingClientId != null && existingClientId != clientId) {
          return RechargeResult(
            success: false,
            error: 'Ce code a déjà été utilisé.',
          );
        }
        if (data['status'] == 'completed') {
          return RechargeResult(
            success: false,
            error: 'Ce code a déjà été utilisé et crédité.',
          );
        }
      }

      double? newBalance;
      final codeUsageRef = preGenerated?.ref ??
          firestore.collection('rechargeCodes').doc(normalizedCode);

      await firestore.runTransaction((tx) async {
        final walletRef = firestore.collection('clientWallets').doc(clientId);
        final walletSnap = await tx.get(walletRef);
        final balance =
            (walletSnap.data()?['balance'] as num?)?.toDouble() ?? 0.0;
        newBalance = balance + creditAmount;

        final codeUsageSnap = await tx.get(codeUsageRef);
        if (codeUsageSnap.exists) {
          final usage = codeUsageSnap.data() ?? <String, dynamic>{};
          final status = (usage['status'] as String? ?? '').toLowerCase();
          if (preGenerated != null) {
            if (status != 'unused' && status != 'available') {
              throw StateError('CODE_ALREADY_USED');
            }
          } else {
            final codeClientId = usage['clientId'] as String?;
            final codeDriverId = usage['driverId'] as String?;
            final isUsedLikeStatus =
                status == 'used' || status == 'pending' || status == 'completed';
            final usedByAnotherUser =
                (codeClientId != null && codeClientId != clientId) ||
                    (codeDriverId != null && codeDriverId.isNotEmpty);
            if (isUsedLikeStatus && usedByAnotherUser) {
              throw StateError('CODE_ALREADY_USED');
            }
            if (isUsedLikeStatus && codeClientId == clientId) {
              throw StateError('CODE_ALREADY_USED_BY_YOU');
            }
          }
        } else if (preGenerated != null) {
          throw StateError('CODE_ALREADY_USED');
        }

        tx.set(
          walletRef,
          {
            'balance': newBalance,
            'updatedAt': FieldValue.serverTimestamp(),
          },
          SetOptions(merge: true),
        );

        final walletTxRef = firestore.collection('walletTransactions').doc();
        tx.set(walletTxRef, {
          'clientId': clientId,
          'type': 'credit',
          'amount': creditAmount,
          'description': 'Recharge $paymentMethod - $normalizedCode',
          'source': preGenerated != null ? 'pre_generated_code' : 'code',
          'transactionCode': normalizedCode,
          'balanceBefore': balance,
          'balanceAfter': newBalance,
          'timestamp': FieldValue.serverTimestamp(),
          'createdAt': FieldValue.serverTimestamp(),
        });

        final clientTxRef = firestore.collection('clientTransactions').doc();
        tx.set(clientTxRef, {
          'clientId': clientId,
          'type': 'recharge',
          'amount': creditAmount,
          'transactionCode': normalizedCode,
          'status': 'completed',
          'paymentMethod': paymentMethod,
          'autoValidated': true,
          'balanceBefore': balance,
          'balanceAfter': newBalance,
          'timestamp': FieldValue.serverTimestamp(),
          'createdAt': FieldValue.serverTimestamp(),
        });

        final txRef = firestore.collection('transactions').doc();
        tx.set(txRef, {
          'clientId': clientId,
          'type': 'recharge',
          'amount': creditAmount,
          'transactionCode': normalizedCode,
          'status': 'completed',
          'paymentMethod': paymentMethod,
          'autoValidated': true,
          'source': 'code',
          'balanceBefore': balance,
          'balanceAfter': newBalance,
          'timestamp': FieldValue.serverTimestamp(),
          'createdAt': FieldValue.serverTimestamp(),
        });

        tx.set(
          codeUsageRef,
          {
            'code': normalizedCode,
            'status': 'used',
            'amount': creditAmount,
            'userType': 'client',
            'clientId': clientId,
            'paymentMethod': paymentMethod,
            'source': preGenerated != null ? 'pre_generated_code' : 'code',
            'isPreGenerated': preGenerated != null,
            'updatedAt': FieldValue.serverTimestamp(),
            'usedAt': FieldValue.serverTimestamp(),
            if (!codeUsageSnap.exists)
              'createdAt': FieldValue.serverTimestamp(),
          },
          SetOptions(merge: true),
        );
      });

      return RechargeResult(
        success: true,
        amount: creditAmount,
        newBalance: newBalance,
        autoValidated: true,
      );
    } on StateError catch (e) {
      if (e.message == 'CODE_ALREADY_USED') {
        return RechargeResult(
          success: false,
          error: 'Ce code a déjà été utilisé.',
        );
      }
      if (e.message == 'CODE_ALREADY_USED_BY_YOU') {
        return RechargeResult(
          success: false,
          error: 'Vous avez déjà utilisé ce code.',
        );
      }
      return RechargeResult(
        success: false,
        error: 'Erreur de validation du code de recharge.',
      );
    } catch (e) {
      debugPrint('Erreur recharge client: $e');
      return RechargeResult(
        success: false,
        error: 'Erreur: ${e.toString()}',
      );
    }
  }

  /// Traite une recharge chauffeur (crédit portefeuille chauffeur)
  static Future<RechargeResult> processRechargeForDriver({
    required String driverId,
    required String rawInput,
    double? expectedAmount,
    String paymentMethod = 'mobile_money',
  }) async {
    if (driverId.isEmpty || rawInput.isEmpty) {
      return RechargeResult(
        success: false,
        error: 'Paramètres manquants',
      );
    }

    final normalizedInput = rawInput.trim();
    final drebaGeneratedCode = _extractDrebaGeneratedCode(normalizedInput);
    final preGeneratedLookup = drebaGeneratedCode != null
        ? await _lookupUnusedPreGeneratedCode(drebaGeneratedCode)
        : null;

    final extracted = extractTransactionCode(normalizedInput, expectedAmount);
    if (extracted == null || extracted.code == null) {
      return RechargeResult(
        success: false,
        error:
            'Impossible d\'extraire le code de transaction. Vérifiez le code complet.',
      );
    }

    final code = extracted.code!;
    final normalizedCode = code.toUpperCase().replaceAll(RegExp(r'\s+'), '');
    final preGenerated = preGeneratedLookup ??
        await _lookupUnusedPreGeneratedCode(normalizedCode);
    final creditAmount = preGenerated?.amount ??
        (extracted.amount > 0 ? extracted.amount : expectedAmount);

    if (preGenerated == null && normalizedCode.startsWith('DREBA-')) {
      return RechargeResult(
        success: false,
        error: 'Code Dréba invalide ou déjà utilisé.',
      );
    }

    if (creditAmount == null || creditAmount <= 0) {
      return RechargeResult(
        success: false,
        error:
            'Montant introuvable dans le code. Utilisez un code Dréba généré par l\'administration.',
      );
    }

    // Vérifications de sécurité via RechargeSecurityService
    final securityService = RechargeSecurityService();

    // Vérifier unicité du code
    final codeCheck = await securityService.verifyCodeUnique(
      code: code,
      userId: driverId,
      userType: 'driver',
    );
    if (codeCheck['unique'] != true) {
      return RechargeResult(
        success: false,
        error: codeCheck['reason'] as String? ??
            codeCheck['error'] as String? ??
            'Ce code a déjà été utilisé.',
      );
    }

    // Vérifier rate limiting (sauf codes pré-générés admin)
    final rateLimitCheck = await securityService.checkRateLimit(
      userId: driverId,
      userType: 'driver',
      skipForPreGeneratedCode: preGenerated != null,
    );
    if (rateLimitCheck['allowed'] != true) {
      return RechargeResult(
        success: false,
        error: rateLimitCheck['reason'] as String? ??
            rateLimitCheck['error'] as String? ??
            'Limite de recharges atteinte. Réessayez plus tard.',
      );
    }

    if (await isCodeBlacklisted(code)) {
      return RechargeResult(
        success: false,
        error: 'Ce code a été bloqué. Contactez le support.',
      );
    }

    final suspicious = detectSuspiciousPatterns(code);
    if (preGenerated == null && suspicious.suspicious) {
      return RechargeResult(
        success: false,
        error: 'Code invalide ou suspect.',
      );
    }

    final isNITA = paymentMethod.toLowerCase() == 'nita' ||
        rawInput.toUpperCase().contains('MYNITA');
    final isValidAmount = _rechargeAmounts.contains(creditAmount) ||
        (creditAmount >= _minCustomAmount &&
            creditAmount <= _maxCustomAmount);
    if (preGenerated == null && !isNITA && !isValidAmount) {
      return RechargeResult(
        success: false,
        error:
            'Montant non autorisé. Utilisez un montant entre $_minCustomAmount et $_maxCustomAmount FCFA.',
      );
    }

    try {
      final firestore = FirebaseFirestore.instance;
      final existingTx = await firestore
          .collection('transactions')
          .where('transactionCode', isEqualTo: normalizedCode)
          .where('status', whereIn: ['completed', 'pending'])
          .limit(1)
          .get();

      if (existingTx.docs.isNotEmpty) {
        final data = existingTx.docs[0].data();
        final existingDriverId = data['driverId'] as String?;
        if (existingDriverId != null && existingDriverId != driverId) {
          return RechargeResult(
            success: false,
            error: 'Ce code a déjà été utilisé.',
          );
        }
        if (data['status'] == 'completed') {
          return RechargeResult(
            success: false,
            error: 'Ce code a déjà été utilisé et crédité.',
          );
        }
      }

      double? newBalance;
      final codeUsageRef = preGenerated?.ref ??
          firestore.collection('rechargeCodes').doc(normalizedCode);

      await firestore.runTransaction((tx) async {
        final codeUsageSnap = await tx.get(codeUsageRef);
        if (codeUsageSnap.exists) {
          final usage = codeUsageSnap.data() ?? <String, dynamic>{};
          final status = (usage['status'] as String? ?? '').toLowerCase();
          if (preGenerated != null) {
            if (status != 'unused' && status != 'available') {
              throw StateError('CODE_ALREADY_USED');
            }
          } else {
            final codeDriverId = usage['driverId'] as String?;
            final codeClientId = usage['clientId'] as String?;
            final isUsedLikeStatus =
                status == 'used' || status == 'pending' || status == 'completed';
            final usedByAnotherUser =
                (codeDriverId != null && codeDriverId != driverId) ||
                    (codeClientId != null && codeClientId.isNotEmpty);
            if (isUsedLikeStatus && usedByAnotherUser) {
              throw StateError('CODE_ALREADY_USED');
            }
            if (isUsedLikeStatus && codeDriverId == driverId) {
              throw StateError('CODE_ALREADY_USED_BY_YOU');
            }
          }
        } else if (preGenerated != null) {
          throw StateError('CODE_ALREADY_USED');
        }

        final creditRef = firestore.collection('driverCredits').doc(driverId);
        final creditSnap = await tx.get(creditRef);
        final balance =
            (creditSnap.data()?['balance'] as num?)?.toDouble() ?? 0.0;
        newBalance = balance + creditAmount;

        final rechargeCredit =
            (creditSnap.data()?['rechargeCredit'] as num?)?.toDouble() ?? 0.0;
        tx.set(
          creditRef,
          {
            'driverId': driverId,
            'balance': newBalance,
            'rechargeCredit': rechargeCredit + creditAmount,
            'updatedAt': FieldValue.serverTimestamp(),
          },
          SetOptions(merge: true),
        );

        final transactionRef = firestore.collection('transactions').doc();
        tx.set(transactionRef, {
          'driverId': driverId,
          'type': 'recharge',
          'amount': creditAmount,
          'transactionCode': normalizedCode,
          'status': 'completed',
          'paymentMethod': paymentMethod,
          'autoValidated': true,
          'balanceBefore': balance,
          'balanceAfter': newBalance,
          'timestamp': FieldValue.serverTimestamp(),
          'createdAt': FieldValue.serverTimestamp(),
        });

        tx.set(
          codeUsageRef,
          {
            'code': normalizedCode,
            'status': 'used',
            'amount': creditAmount,
            'userType': 'driver',
            'driverId': driverId,
            'paymentMethod': paymentMethod,
            'source': preGenerated != null ? 'pre_generated_code' : 'code',
            'isPreGenerated': preGenerated != null,
            'updatedAt': FieldValue.serverTimestamp(),
            'usedAt': FieldValue.serverTimestamp(),
            if (!codeUsageSnap.exists)
              'createdAt': FieldValue.serverTimestamp(),
          },
          SetOptions(merge: true),
        );
      });

      return RechargeResult(
        success: true,
        amount: creditAmount,
        newBalance: newBalance,
        autoValidated: true,
      );
    } on StateError catch (e) {
      if (e.message == 'CODE_ALREADY_USED') {
        return RechargeResult(
          success: false,
          error: 'Ce code a déjà été utilisé.',
        );
      }
      if (e.message == 'CODE_ALREADY_USED_BY_YOU') {
        return RechargeResult(
          success: false,
          error: 'Vous avez déjà utilisé ce code.',
        );
      }
      return RechargeResult(
        success: false,
        error: 'Erreur de validation du code de recharge.',
      );
    } catch (e) {
      debugPrint('Erreur recharge chauffeur: $e');
      return RechargeResult(
        success: false,
        error: 'Erreur: ${e.toString()}',
      );
    }
  }
}

// Classes de résultats
class TransactionCodeExtraction {
  final double amount;
  final String? code;
  final double confidence;

  TransactionCodeExtraction({
    required this.amount,
    required this.code,
    required this.confidence,
  });
}

class SuspiciousPatternResult {
  final bool suspicious;
  final List<String> reasons;

  SuspiciousPatternResult({
    required this.suspicious,
    required this.reasons,
  });
}

class RechargeResult {
  final bool success;
  final double? amount;
  final double? newBalance;
  final String? error;
  final bool? autoValidated;
  final String? transactionId;
  final bool? isPreGenerated;

  RechargeResult({
    required this.success,
    this.amount,
    this.newBalance,
    this.error,
    this.autoValidated,
    this.transactionId,
    this.isPreGenerated,
  });
}
