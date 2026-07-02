import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import 'platform_file_io.dart' if (dart.library.html) 'platform_file_stub.dart';

/// Partage un fichier (PNG/PDF) — compatible web et mobile.
Future<void> shareExportBytes({
  required Uint8List bytes,
  required String filename,
  required String mimeType,
  String? text,
}) async {
  if (kIsWeb) {
    await Share.shareXFiles(
      [XFile.fromData(bytes, mimeType: mimeType, name: filename)],
      text: text,
    );
    return;
  }
  final dir = await getTemporaryDirectory();
  final path = '${dir.path}/$filename';
  await writeBytesToPath(path, bytes);
  await Share.shareXFiles([XFile(path)], text: text);
}
