import 'dart:typed_data';

import 'package:dreba_taxi_vtc/core/utils/universal_image_normalizer.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

void main() {
  test('convertit un PNG en JPEG sans rejeter le format', () {
    final source = img.Image(width: 12, height: 8);
    for (var y = 0; y < source.height; y++) {
      for (var x = 0; x < source.width; x++) {
        source.setPixelRgb(x, y, 40, 120, 200);
      }
    }
    final png = Uint8List.fromList(img.encodePng(source));
    final prepared = universalImagePrepareSync(png);

    expect(UniversalImageNormalizer.isJpeg(prepared), isTrue);
    expect(prepared, isNotEmpty);
  });

  test('conserve les octets si le format est illisible', () {
    final raw = Uint8List.fromList([0x00, 0x01, 0x02, 0x03, 0x04]);
    final prepared = universalImagePrepareSync(raw);
    expect(prepared, equals(raw));
  });
}
