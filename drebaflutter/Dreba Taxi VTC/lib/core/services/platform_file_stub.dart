import 'dart:typed_data';

Future<void> writeBytesToPath(String path, Uint8List bytes) async {
  throw UnsupportedError('writeBytesToPath non disponible sur cette plateforme');
}

Future<Uint8List> readNativeFileBytes(String path) async {
  throw UnsupportedError('readNativeFileBytes non disponible sur cette plateforme');
}
