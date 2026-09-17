import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show debugPrint, kIsWeb;
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image/image.dart' as img;

/// Type de photo du dossier chauffeur.
enum DriverDocumentPhotoType {
  profile,
  identityCard,
  license,
  vehicle,
}

/// Niveau de qualité (indicatif — ne bloque jamais l'inscription).
enum DriverPhotoAnalysisLevel {
  excellent,
  acceptable,
  weak,
  unavailable,
}

/// Résultat d'analyse locale (qualité + lisibilité document).
class DriverDocumentPhotoAnalysisResult {
  final DriverDocumentPhotoType photoType;
  final int score;
  final DriverPhotoAnalysisLevel level;
  final bool looksValid;
  final List<String> warnings;
  final List<String> passedChecks;
  final Map<String, dynamic> metrics;
  final String summary;

  const DriverDocumentPhotoAnalysisResult({
    required this.photoType,
    required this.score,
    required this.level,
    required this.looksValid,
    required this.warnings,
    required this.passedChecks,
    required this.metrics,
    required this.summary,
  });

  bool get isAdvisoryOnly => true;

  Map<String, dynamic> toFirestoreMap() => {
        'photoType': photoType.name,
        'score': score,
        'level': level.name,
        'looksValid': looksValid,
        'blocking': false,
        'warnings': warnings,
        'passedChecks': passedChecks,
        'metrics': metrics,
        'summary': summary,
        'analyzedAt': DateTime.now().toIso8601String(),
      };

  factory DriverDocumentPhotoAnalysisResult.unavailable(
    DriverDocumentPhotoType type,
    String reason,
  ) {
    return DriverDocumentPhotoAnalysisResult(
      photoType: type,
      score: 0,
      level: DriverPhotoAnalysisLevel.unavailable,
      looksValid: false,
      warnings: [reason],
      passedChecks: const [],
      metrics: const {},
      summary: 'Analyse indisponible — validation manuelle admin.',
    );
  }
}

/// Analyse locale des photos (résolution, netteté, luminosité, OCR document).
/// Ne bloque jamais le dossier : aide le chauffeur et l'admin.
class DriverDocumentPhotoAnalysisService {
  static final TextRecognizer? _recognizer = kIsWeb
      ? null
      : TextRecognizer(script: TextRecognitionScript.latin);

  static DriverPhotoAnalysisLevel _levelFromScore(int score) {
    if (score >= 80) return DriverPhotoAnalysisLevel.excellent;
    if (score >= 55) return DriverPhotoAnalysisLevel.acceptable;
    return DriverPhotoAnalysisLevel.weak;
  }

  Future<DriverDocumentPhotoAnalysisResult> analyze(
    Uint8List bytes,
    DriverDocumentPhotoType type, {
    String? nativeFilePath,
  }) async {
    try {
      if (bytes.isEmpty) {
        return DriverDocumentPhotoAnalysisResult.unavailable(
          type,
          'Fichier image vide.',
        );
      }

      final decoded = img.decodeImage(bytes);
      if (decoded == null) {
        return DriverDocumentPhotoAnalysisResult.unavailable(
          type,
          'Analyse visuelle limitée pour ce format — le fichier est quand même utilisable.',
        );
      }

      final width = decoded.width;
      final height = decoded.height;
      final shortest = math.min(width, height);
      final aspect = width / height;

      final sample = img.copyResize(
        decoded,
        width: math.min(480, width),
        height: math.min(480, height),
      );
      final gray = img.grayscale(sample);
      final brightness = _averageLuminance(gray);
      final blurScore = _laplacianVariance(gray);
      final contrast = _contrast(gray);

      String? ocrText;
      int textLength = 0;
      int digitCount = 0;
      if (!kIsWeb &&
          _recognizer != null &&
          nativeFilePath != null &&
          nativeFilePath.isNotEmpty) {
        try {
          ocrText = await _recognizeText(nativeFilePath);
          textLength = ocrText.replaceAll(RegExp(r'\s'), '').length;
          digitCount = RegExp(r'\d').allMatches(ocrText).length;
        } catch (e) {
          debugPrint('Analyse OCR photo ${type.name}: $e');
        }
      }

      final warnings = <String>[];
      final passed = <String>[];
      var score = 100;

      void penalize(int points, String warning) {
        score -= points;
        warnings.add(warning);
      }

      void pass(String check) => passed.add(check);

      // Résolution
      final minShort = switch (type) {
        DriverDocumentPhotoType.profile => 320,
        DriverDocumentPhotoType.identityCard => 400,
        DriverDocumentPhotoType.license => 400,
        DriverDocumentPhotoType.vehicle => 480,
      };
      if (shortest >= minShort) {
        pass('Résolution suffisante (${width}x$height)');
      } else {
        penalize(25, 'Résolution faible — rapprochez ou recadrez.');
      }

      // Netteté (variance Laplacienne — plus haut = plus net)
      if (blurScore >= 120) {
        pass('Image nette');
      } else if (blurScore >= 60) {
        penalize(12, 'Légèrement floue — stabilisez l\'appareil.');
      } else {
        penalize(28, 'Photo floue — reprenez la photo.');
      }

      // Luminosité
      if (brightness >= 45 && brightness <= 210) {
        pass('Luminosité correcte');
      } else if (brightness < 45) {
        penalize(18, 'Photo trop sombre — augmentez la lumière.');
      } else {
        penalize(15, 'Photo surexposée — évitez le contre-jour.');
      }

      // Contraste
      if (contrast >= 18) {
        pass('Contraste acceptable');
      } else {
        penalize(10, 'Contraste faible — vérifiez la lisibilité.');
      }

      switch (type) {
        case DriverDocumentPhotoType.profile:
          if (aspect >= 0.55 && aspect <= 1.35) {
            pass('Cadrage portrait adapté');
          } else {
            penalize(8, 'Cadrez votre visage en portrait.');
          }
          if (kIsWeb || ocrText == null) {
            penalize(5, 'Analyse visage limitée sur cette plateforme.');
          } else if (textLength <= 60) {
            pass('Photo type portrait (peu de texte)');
          } else {
            penalize(15, 'Beaucoup de texte détecté — utilisez une photo visage.');
          }
          break;

        case DriverDocumentPhotoType.identityCard:
        case DriverDocumentPhotoType.license:
          if (kIsWeb || ocrText == null) {
            penalize(8, 'OCR indisponible — l\'admin vérifiera le document.');
          } else if (textLength >= 12) {
            pass('Texte du document détecté (lisible)');
            if (digitCount >= 3) pass('Numéros détectés sur le document');
          } else {
            penalize(22, 'Document peu lisible — texte insuffisant.');
          }
          final upper = (ocrText ?? '').toUpperCase();
          final docKeywords = type == DriverDocumentPhotoType.identityCard
              ? ['IDENTITE', 'IDENTITÉ', 'CARTE', 'NIGER', 'REPUBLIQUE', 'RÉPUBLIQUE', 'CNI']
              : ['PERMIS', 'CONDUITE', 'LICENCE', 'LICENSE', 'DRIVING'];
          if (upper.isNotEmpty && docKeywords.any(upper.contains)) {
            pass('Mots-clés document reconnus');
            score = math.min(100, score + 5);
          }
          if (aspect >= 1.1 && aspect <= 2.2) {
            pass('Format document horizontal');
          } else {
            penalize(6, 'Cadrez le document à plat, en entier.');
          }
          break;

        case DriverDocumentPhotoType.vehicle:
          if (shortest >= 600) {
            pass('Bonne résolution véhicule');
          }
          if (kIsWeb || ocrText == null) {
            pass('Photo véhicule enregistrée');
          } else if (digitCount >= 2 || textLength >= 4) {
            pass('Plaque ou marque potentiellement visible');
          } else {
            penalize(8, 'Plaque peu visible — incluez l\'avant ou l\'arrière.');
          }
          break;
      }

      score = score.clamp(0, 100);
      final level = _levelFromScore(score);
      final looksValid = score >= 55;

      final summary = switch (level) {
        DriverPhotoAnalysisLevel.excellent =>
          'Photo conforme — bonne qualité pour validation.',
        DriverPhotoAnalysisLevel.acceptable =>
          'Photo acceptable — l\'admin confirmera manuellement.',
        DriverPhotoAnalysisLevel.weak =>
          'Qualité limitée — vous pouvez continuer, l\'admin vérifiera.',
        DriverPhotoAnalysisLevel.unavailable =>
          'Analyse indisponible — validation manuelle admin.',
      };

      return DriverDocumentPhotoAnalysisResult(
        photoType: type,
        score: score,
        level: level,
        looksValid: looksValid,
        warnings: warnings,
        passedChecks: passed,
        metrics: {
          'width': width,
          'height': height,
          'aspectRatio': double.parse(aspect.toStringAsFixed(2)),
          'brightness': double.parse(brightness.toStringAsFixed(1)),
          'blurScore': double.parse(blurScore.toStringAsFixed(1)),
          'contrast': double.parse(contrast.toStringAsFixed(1)),
          if (ocrText != null) 'ocrTextLength': textLength,
          if (ocrText != null) 'ocrDigitCount': digitCount,
          'ocrAvailable': !kIsWeb,
        },
        summary: summary,
      );
    } catch (e) {
      debugPrint('Analyse photo ${type.name}: $e');
      return DriverDocumentPhotoAnalysisResult.unavailable(
        type,
        'Analyse impossible — vous pouvez quand même soumettre le dossier.',
      );
    }
  }

  Future<String> _recognizeText(String path) async {
    final input = InputImage.fromFilePath(path);
    final result = await _recognizer!.processImage(input);
    return result.text;
  }

  double _averageLuminance(img.Image gray) {
    if (gray.width == 0 || gray.height == 0) return 0;
    var sum = 0.0;
    final stepX = math.max(1, gray.width ~/ 40);
    final stepY = math.max(1, gray.height ~/ 40);
    var count = 0;
    for (var y = 0; y < gray.height; y += stepY) {
      for (var x = 0; x < gray.width; x += stepX) {
        sum += gray.getPixel(x, y).r;
        count++;
      }
    }
    return count == 0 ? 0 : sum / count;
  }

  double _contrast(img.Image gray) {
    if (gray.width == 0 || gray.height == 0) return 0;
    final values = <double>[];
    final stepX = math.max(1, gray.width ~/ 40);
    final stepY = math.max(1, gray.height ~/ 40);
    for (var y = 0; y < gray.height; y += stepY) {
      for (var x = 0; x < gray.width; x += stepX) {
        values.add(gray.getPixel(x, y).r.toDouble());
      }
    }
    if (values.isEmpty) return 0;
    final mean = values.reduce((a, b) => a + b) / values.length;
    var variance = 0.0;
    for (final v in values) {
      variance += (v - mean) * (v - mean);
    }
    return math.sqrt(variance / values.length);
  }

  /// Variance du Laplacien (échantillonnée) — indicateur de netteté.
  double _laplacianVariance(img.Image gray) {
    if (gray.width < 3 || gray.height < 3) return 0;
    final values = <double>[];
    final step = math.max(1, gray.width ~/ 60);
    for (var y = 1; y < gray.height - 1; y += step) {
      for (var x = 1; x < gray.width - 1; x += step) {
        final c = gray.getPixel(x, y).r.toDouble();
        final lap = -4 * c +
            gray.getPixel(x - 1, y).r +
            gray.getPixel(x + 1, y).r +
            gray.getPixel(x, y - 1).r +
            gray.getPixel(x, y + 1).r;
        values.add(lap);
      }
    }
    if (values.isEmpty) return 0;
    final mean = values.reduce((a, b) => a + b) / values.length;
    var variance = 0.0;
    for (final v in values) {
      variance += (v - mean) * (v - mean);
    }
    return variance / values.length;
  }

  static Map<String, dynamic> buildReport(
    Map<DriverDocumentPhotoType, DriverDocumentPhotoAnalysisResult?> results,
  ) {
    final entries = <String, dynamic>{};
    var totalScore = 0;
    var counted = 0;
    for (final entry in results.entries) {
      final r = entry.value;
      if (r == null) continue;
      entries[entry.key.name] = r.toFirestoreMap();
      if (r.level != DriverPhotoAnalysisLevel.unavailable) {
        totalScore += r.score;
        counted++;
      }
    }
    return {
      'photos': entries,
      'averageScore': counted == 0 ? null : (totalScore / counted).round(),
      'advisoryOnly': true,
      'analyzedAt': DateTime.now().toIso8601String(),
    };
  }
}
