import 'dart:io';

import 'package:flutter/foundation.dart' show debugPrint, kIsWeb;
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf_to_image_converter/pdf_to_image_converter.dart';

/// Critères de validation Dréba pour reçus de recharge.
/// - Destinataire : Bachir Maty / Maty Bachir (avec ou sans Issoufou)
/// - Téléphone : 87776776 (avec ou sans préfixe +227, 00227)
/// - Montant : montant à recharger
/// - Date : pas dépassée (2 jours max)
const String _kDrebaPhone = '87776776';
const int _kMaxReceiptAgeDays = 2;

/// Résultat de la lecture OCR avec validation Dréba.
class OcrReceiptResult {
  final double? amount;
  final bool drebaValid;
  final String? errorMessage;

  const OcrReceiptResult({
    this.amount,
    required this.drebaValid,
    this.errorMessage,
  });
}

/// Service OCR pour extraire et valider les reçus de recharge NITA/AMANA.
/// Valide : Destinataire (Bachir Maty / Maty Bachir), Téléphone (87776776),
/// Montant, Date (max 2 jours).
class RechargeOcrService {
  static final TextRecognizer _recognizer =
      TextRecognizer(script: TextRecognitionScript.latin);

  /// Vérifie la présence du destinataire Dréba (Bachir Maty, Maty Bachir, etc.).
  static bool _textContainsRecipient(String text) {
    final normalized = text
        .toLowerCase()
        .replaceAll(RegExp(r'[éèêë]'), 'e')
        .replaceAll(RegExp(r'[àâä]'), 'a')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (normalized.isEmpty) return false;
    const patterns = [
      'bachir maty',
      'maty bachir',
      'bachir maty issoufou',
      'maty bachir issoufou',
      'issoufou bachir maty',
      'issoufou maty bachir',
    ];
    return patterns.any((p) => normalized.contains(p));
  }

  /// Vérifie la présence du numéro Dréba 87776776 (avec ou sans préfixe).
  static bool _textContainsDrebaPhone(String text) {
    final digits = text.replaceAll(RegExp(r'\D'), '');
    if (digits.contains(_kDrebaPhone)) return true;
    final patterns = [
      '87776776',
      '22787776776',
      '+22787776776',
      '0022787776776',
    ];
    return patterns.any((p) => text.replaceAll(RegExp(r'\s'), '').contains(p));
  }

  /// Parse une date depuis le texte du reçu (formats : JJ/MM/AAAA, JJ-MM-AA, AAAA-MM-JJ).
  static DateTime? _parseDateFromText(String text) {
    final fullText = text.replaceAll(RegExp(r'\s+'), ' ');
    final dmyRe = RegExp(r'(\d{1,2})[/\-\.](\d{1,2})[/\-\.](\d{2,4})');
    final ymdRe = RegExp(r'(\d{4})[/\-\.](\d{1,2})[/\-\.](\d{1,2})');
    for (final m in dmyRe.allMatches(fullText)) {
      try {
        final d = int.parse(m.group(1)!);
        final mo = int.parse(m.group(2)!);
        var y = int.parse(m.group(3)!);
        if (y < 100) y += 2000;
        if (d >= 1 && d <= 31 && mo >= 1 && mo <= 12 && y >= 2020 && y <= 2030) {
          return DateTime(y, mo, d);
        }
      } catch (_) {}
    }
    for (final m in ymdRe.allMatches(fullText)) {
      try {
        var y = int.parse(m.group(1)!);
        final mo = int.parse(m.group(2)!);
        final d = int.parse(m.group(3)!);
        if (y < 100) y += 2000;
        if (d >= 1 && d <= 31 && mo >= 1 && mo <= 12 && y >= 2020 && y <= 2030) {
          return DateTime(y, mo, d);
        }
      } catch (_) {}
    }
    return null;
  }

  /// Vérifie que la date du reçu n'est pas dépassée (max 2 jours).
  static bool _isDateValid(DateTime? date) {
    if (date == null) return true;
    final now = DateTime.now();
    final limit = now.subtract(const Duration(days: _kMaxReceiptAgeDays));
    return !date.isBefore(limit) && !date.isAfter(now.add(const Duration(days: 1)));
  }

  /// Valide que le texte contient les critères Dréba.
  /// Numéro 87776776 requis ; destinataire (Bachir Maty/Maty Bachir) accepté.
  static bool _textMatchesDrebaReceipt(String text) {
    final hasPhone = _textContainsDrebaPhone(text);
    if (!hasPhone) return false;
    final hasRecipient = _textContainsRecipient(text);
    final hasDreba = text.toLowerCase().contains('dreba') ||
        text.toLowerCase().contains('dréba');
    return hasPhone && (hasRecipient || hasDreba);
  }

  /// Extrait le montant et valide le reçu Dréba (destinataire, téléphone, date).
  /// Gère les images (jpg, png, etc.) et les PDF (conversion de la 1re page en image).
  static Future<OcrReceiptResult> extractAmountAndValidateDreba(File file) async {
    if (!file.existsSync()) {
      return const OcrReceiptResult(
          drebaValid: false, errorMessage: 'Fichier introuvable.');
    }
    final path = file.path.toLowerCase();
    File? imageFile = file;
    File? tempPdfImage;

    if (path.endsWith('.pdf')) {
      final converter = PdfImageConverter();
      try {
        await converter.openPdf(file.path);
        if (converter.pageCount < 1) {
          return const OcrReceiptResult(
              drebaValid: false,
              errorMessage: 'PDF vide ou corrompu. Utilisez une photo du reçu.');
        }
        final imageBytes =
            await converter.renderPage(0, quality: RenderQuality.high);

        final tempDir = await getTemporaryDirectory();
        final tempPath =
            '${tempDir.path}/dreba_ocr_pdf_${DateTime.now().millisecondsSinceEpoch}.png';
        tempPdfImage = File(tempPath);
        await tempPdfImage.writeAsBytes(imageBytes as List<int>);
        imageFile = tempPdfImage;
      } catch (e) {
        debugPrint('Conversion PDF -> image: $e');
        return const OcrReceiptResult(
            drebaValid: false,
            errorMessage:
                'Impossible de lire le PDF. Réessayez avec une photo du reçu.');
      } finally {
        if (converter.isOpen) await converter.closePdf();
      }
    }

    try {
      final inputImage = InputImage.fromFilePath(imageFile.path);
      final recognizedText = await _recognizer.processImage(inputImage);
      final text = recognizedText.text;

      if (text.isEmpty) {
        return const OcrReceiptResult(
            drebaValid: false,
            errorMessage: 'Reçu illisible : aucun texte détecté.');
      }

      if (!_textMatchesDrebaReceipt(text)) {
        return const OcrReceiptResult(
          drebaValid: false,
          errorMessage:
              'Reçu incorrect : Destinataire ou Numéro Dréba non trouvés.',
        );
      }

      final receiptDate = _parseDateFromText(text);
      if (!_isDateValid(receiptDate)) {
        return const OcrReceiptResult(
          drebaValid: false,
          errorMessage:
              'Reçu expiré : la date doit être de moins de $_kMaxReceiptAgeDays jours.',
        );
      }

      final amount = _parseAmountFromText(text);
      if (amount != null && amount >= 500 && amount <= 500000) {
        return OcrReceiptResult(amount: amount, drebaValid: true);
      }
      return const OcrReceiptResult(
        drebaValid: true,
        errorMessage:
            'Reçu illisible : montant non détecté. Vérifiez la qualité de la photo.',
      );
    } catch (e) {
      debugPrint('OCR erreur: $e');
      return const OcrReceiptResult(
        drebaValid: false,
        errorMessage:
            'Erreur de lecture du document. Réessayez avec une image plus nette.',
      );
    } finally {
      if (tempPdfImage != null && tempPdfImage.existsSync()) {
        try {
          await tempPdfImage.delete();
        } catch (_) {}
      }
    }
  }

  /// Extrait le montant (en FCFA) d'une image ou PDF de reçu.
  /// Retourne le montant trouvé ou null si non détecté.
  /// À privilégier [extractAmountAndValidateDreba] pour la sécurité (vérification Dréba).
  static Future<double?> extractAmountFromReceipt(File file) async {
    final result = await extractAmountAndValidateDreba(file);
    return result.drebaValid ? result.amount : null;
  }

  static double? _parseAmountFromText(String text) {
    final lines = text.split(RegExp(r'[\n\r]+'));
    double? bestAmount;

    final amountPatterns = [
      RegExp(r'(\d[\d\s]*)\s*FCFA', caseSensitive: false),
      RegExp(r'(\d[\d\s]*)\s*F\b', caseSensitive: false),
      RegExp(r'montant[:\s]*(\d[\d\s]*)', caseSensitive: false),
      RegExp(r'amount[:\s]*(\d[\d\s]*)', caseSensitive: false),
      RegExp(r'total[:\s]*(\d[\d\s]*)', caseSensitive: false),
      RegExp(r'\b(\d{3,6})\b'),
    ];

    for (final line in lines) {
      final cleanLine = line.trim();
      if (cleanLine.isEmpty) continue;

      for (final pattern in amountPatterns) {
        final match = pattern.firstMatch(cleanLine);
        if (match != null) {
          final numStr = match.group(1)!.replaceAll(RegExp(r'\s'), '');
          final value = double.tryParse(numStr);
          if (value != null &&
              value >= 500 &&
              value <= 500000 &&
              value == value.roundToDouble()) {
            if (bestAmount == null || (value > bestAmount && value <= 100000)) {
              bestAmount = value;
            }
          }
        }
      }
    }

    return bestAmount;
  }

  /// Lecture OCR depuis [XFile] (mobile). Sur web, utiliser un montant saisi manuellement.
  static Future<OcrReceiptResult> extractAmountAndValidateFromXFile(
    XFile file,
  ) async {
    if (kIsWeb) {
      return const OcrReceiptResult(
        drebaValid: false,
        errorMessage: 'OCR indisponible sur le web.',
      );
    }
    final path = file.path;
    if (path == null || path.isEmpty) {
      return const OcrReceiptResult(
        drebaValid: false,
        errorMessage: 'Fichier illisible.',
      );
    }
    return extractAmountAndValidateDreba(File(path));
  }

  static void dispose() {
    _recognizer.close();
  }
}
