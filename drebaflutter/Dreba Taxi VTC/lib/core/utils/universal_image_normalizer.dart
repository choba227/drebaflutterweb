import 'dart:typed_data';

import 'package:flutter/foundation.dart' show compute, kIsWeb;
import 'package:image/image.dart' as img;

/// Convertit n'importe quels octets d'image vers un JPEG d'upload.
/// Si le décodage est impossible, les octets d'origine sont conservés
/// (aucun format n'est rejeté côté app).
class UniversalImageNormalizer {
  static const int maxDimension = 1920;
  static const int jpegQuality = 85;

  static bool isJpeg(Uint8List bytes) {
    return bytes.length >= 3 &&
        bytes[0] == 0xFF &&
        bytes[1] == 0xD8 &&
        bytes[2] == 0xFF;
  }

  static Future<Uint8List> prepare(Uint8List bytes) async {
    if (bytes.isEmpty) return bytes;
    if (kIsWeb) {
      return universalImagePrepareSync(bytes);
    }
    return compute(universalImagePrepareSync, bytes);
  }
}

Uint8List universalImagePrepareSync(Uint8List bytes) {
  try {
    final decoded = img.decodeImage(bytes);
    if (decoded == null) return bytes;

    var out = decoded;
    if (out.width > UniversalImageNormalizer.maxDimension ||
        out.height > UniversalImageNormalizer.maxDimension) {
      out = img.copyResize(
        out,
        width: out.width >= out.height
            ? UniversalImageNormalizer.maxDimension
            : null,
        height: out.height > out.width
            ? UniversalImageNormalizer.maxDimension
            : null,
        interpolation: img.Interpolation.linear,
      );
    }
    return Uint8List.fromList(
      img.encodeJpg(out, quality: UniversalImageNormalizer.jpegQuality),
    );
  } catch (_) {
    return bytes;
  }
}
