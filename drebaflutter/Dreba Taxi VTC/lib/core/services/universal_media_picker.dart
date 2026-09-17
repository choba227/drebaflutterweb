import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show debugPrint, kIsWeb;
import 'package:image_picker/image_picker.dart';

import '../utils/universal_image_normalizer.dart';

class PickedUploadMedia {
  const PickedUploadMedia({
    required this.uploadFile,
    required this.bytes,
    required this.displayName,
    this.nativeFilePath,
  });

  final XFile uploadFile;
  final Uint8List bytes;
  final String displayName;
  final String? nativeFilePath;
}

/// Sélection photo sans blocage de format (web / Android / iOS).
///
/// - Web galerie : FilePicker `any` (évite le canvas d'image_picker).
/// - Mobile : conversion native JPEG, puis FilePicker si le picker refuse le format.
class UniversalMediaPicker {
  UniversalMediaPicker({ImagePicker? imagePicker})
      : _imagePicker = imagePicker ?? ImagePicker();

  final ImagePicker _imagePicker;

  Future<PickedUploadMedia?> pick(ImageSource source) async {
    final picked = await _pickRaw(source);
    if (picked == null) return null;
    return _normalizePicked(
      picked,
      nativePath: kIsWeb ? null : picked.path,
    );
  }

  Future<XFile?> _pickRaw(ImageSource source) async {
    if (kIsWeb && source == ImageSource.gallery) {
      return _fromFilePickerRaw();
    }

    if (!kIsWeb) {
      try {
        return await _imagePicker.pickImage(
          source: source,
          maxWidth: 1920,
          maxHeight: 1920,
          imageQuality: 85,
        );
      } catch (e) {
        debugPrint('Picker natif compressé refusé ($e), fallback sans conversion');
        if (source == ImageSource.gallery) {
          return _fromFilePickerRaw();
        }
        return _imagePicker.pickImage(source: source);
      }
    }

    try {
      return await _imagePicker.pickImage(source: source);
    } catch (e) {
      debugPrint('Picker web caméra refusé ($e), fallback fichiers');
      return _fromFilePickerRaw();
    }
  }

  Future<XFile?> _fromFilePickerRaw() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.any,
      allowMultiple: false,
      withData: true,
    );
    if (result == null || result.files.isEmpty) return null;
    final file = result.files.single;
    final name = file.name.isNotEmpty ? file.name : 'photo.jpg';
    Uint8List? bytes = file.bytes;
    if ((bytes == null || bytes.isEmpty) &&
        file.path != null &&
        file.path!.isNotEmpty) {
      bytes = await XFile(file.path!).readAsBytes();
    }
    if (bytes == null || bytes.isEmpty) {
      throw Exception('Fichier vide ou illisible.');
    }
    final path = file.path;
    if (!kIsWeb && path != null && path.isNotEmpty) {
      return XFile(path, name: name, mimeType: _mimeForExtension(file.extension));
    }
    return XFile.fromData(
      bytes,
      name: name,
      mimeType: _mimeForExtension(file.extension),
    );
  }

  Future<PickedUploadMedia> _normalizePicked(
    XFile picked, {
    String? nativePath,
  }) async {
    final raw = await picked.readAsBytes();
    if (raw.isEmpty) {
      throw Exception('Image vide ou illisible.');
    }
    final prepared = await UniversalImageNormalizer.prepare(raw);
    final jpeg = UniversalImageNormalizer.isJpeg(prepared);
    final displayName = picked.name.isNotEmpty
        ? picked.name
        : (picked.path.split('/').last.isNotEmpty
            ? picked.path.split('/').last
            : 'photo.jpg');
    final uploadName = jpeg
        ? _asJpegFileName(displayName)
        : (displayName.contains('.') ? displayName : '$displayName.bin');
    final usableNative = nativePath != null &&
            nativePath.isNotEmpty &&
            !nativePath.startsWith('blob:')
        ? nativePath
        : null;
    return PickedUploadMedia(
      uploadFile: XFile.fromData(
        prepared,
        name: uploadName,
        mimeType:
            jpeg ? 'image/jpeg' : (picked.mimeType ?? 'application/octet-stream'),
      ),
      bytes: prepared,
      displayName: displayName,
      nativeFilePath: usableNative,
    );
  }

  String _asJpegFileName(String name) {
    final base = name.contains('.')
        ? name.substring(0, name.lastIndexOf('.'))
        : name;
    final safe = base.trim().isEmpty ? 'photo' : base;
    return '$safe.jpg';
  }

  String? _mimeForExtension(String? ext) {
    if (ext == null || ext.isEmpty) return null;
    final e = ext.toLowerCase();
    if (e == 'jpg' || e == 'jpeg' || e == 'jpe' || e == 'jfif') return 'image/jpeg';
    if (e == 'png') return 'image/png';
    if (e == 'gif') return 'image/gif';
    if (e == 'webp') return 'image/webp';
    if (e == 'bmp' || e == 'dib') return 'image/bmp';
    if (e == 'tif' || e == 'tiff') return 'image/tiff';
    if (e == 'heic') return 'image/heic';
    if (e == 'heif') return 'image/heif';
    if (e == 'avif') return 'image/avif';
    if (e == 'svg' || e == 'svgz') return 'image/svg+xml';
    if (e == 'pdf') return 'application/pdf';
    return 'application/octet-stream';
  }
}
