import 'dart:typed_data';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart' show debugPrint, kIsWeb;
import 'package:image_picker/image_picker.dart';

import '../utils/universal_image_normalizer.dart';
import 'imgbb_service.dart';
import 'platform_file_io.dart' if (dart.library.html) 'platform_file_stub.dart';
import 'universal_media_picker.dart';

/// Service de stockage des fichiers.
/// - Images : ImgBB sur mobile (JPEG normalisé), Firebase Storage sur web
/// - PDF (reçus OCR) → Firebase Storage sur mobile, photo requise sur web
class StorageService {
  final FirebaseStorage _storage = FirebaseStorage.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final ImgBBService _imgbb = ImgBBService();
  final UniversalMediaPicker _mediaPicker = UniversalMediaPicker();

  static const _pdfExtensions = ['pdf'];
  static const int _maxImageSizeBytes = 8 * 1024 * 1024;
  static const int _maxRawUploadBytes = 32 * 1024 * 1024;

  bool _isPdfPath(String path, [String? contentType]) {
    if (contentType != null && contentType.toLowerCase() == 'application/pdf') {
      return true;
    }
    final name = path.split('/').last.toLowerCase();
    final ext = name.contains('.') ? name.split('.').last : '';
    return _pdfExtensions.contains(ext);
  }

  bool _isImageUpload(String path, XFile? file, [String? contentType]) {
    final mime = (contentType ?? file?.mimeType ?? '').toLowerCase();
    if (mime == 'application/pdf') return false;
    if (mime.startsWith('image/')) return true;
    if (_isPdfPath(path, mime.isEmpty ? null : mime)) return false;
    return true;
  }

  String _ensureUploadPath(String path, XFile file) {
    if (_isPdfPath(path, file.mimeType)) return path;
    final lastSegment = path.split('/').last;
    if (lastSegment.contains('.')) {
      return path;
    }
    return '$path.jpg';
  }

  String _contentTypeForPath(String path, [String? explicit]) {
    if (explicit != null && explicit.isNotEmpty) return explicit;
    final ext = path.split('.').last.toLowerCase();
    return switch (ext) {
      'png' => 'image/png',
      'gif' => 'image/gif',
      'webp' => 'image/webp',
      'bmp' || 'dib' => 'image/bmp',
      'tif' || 'tiff' => 'image/tiff',
      'heic' => 'image/heic',
      'heif' => 'image/heif',
      'avif' => 'image/avif',
      'svg' || 'svgz' => 'image/svg+xml',
      'pdf' => 'application/pdf',
      'jpg' || 'jpeg' || 'jpe' || 'jfif' => 'image/jpeg',
      _ => 'image/jpeg',
    };
  }

  Future<void> _ensureAuthForStorage() async {
    if (_auth.currentUser != null) return;
    await _auth.signInAnonymously();
  }

  Future<String> _uploadBytesToFirebase(
    Uint8List bytes,
    String path, {
    String? contentType,
  }) async {
    await _ensureAuthForStorage();
    final ref = _storage.ref().child(path);
    final metadata = SettableMetadata(
      contentType: contentType ?? _contentTypeForPath(path),
    );
    final snapshot = await ref.putData(bytes, metadata);
    return snapshot.ref.getDownloadURL();
  }

  Future<String> uploadImageBytes(
    Uint8List bytes,
    String path, {
    String? contentType,
  }) async {
    if (bytes.isEmpty) {
      throw Exception('L\'image est vide.');
    }
    final prepared = await UniversalImageNormalizer.prepare(bytes);
    if (prepared.length > _maxRawUploadBytes) {
      throw Exception('Le fichier est trop grand. Taille maximale: 32MB');
    }
    if (prepared.length > _maxImageSizeBytes &&
        UniversalImageNormalizer.isJpeg(prepared)) {
      throw Exception('L\'image est trop grande. Taille maximale: 8MB');
    }
    final jpeg = UniversalImageNormalizer.isJpeg(prepared);
    final name = path.replaceAll(RegExp(r'[/\\]'), '_');
    final mime = jpeg ? 'image/jpeg' : _contentTypeForPath(path, contentType);

    if (kIsWeb) {
      try {
        return await _uploadBytesToFirebase(
          prepared,
          path,
          contentType: mime,
        );
      } catch (e) {
        debugPrint('Firebase Storage web échoué, tentative ImgBB: $e');
        if (!jpeg) {
          rethrow;
        }
        return _imgbb.uploadImageBytes(prepared, name: name);
      }
    }

    if (jpeg) {
      try {
        return await _imgbb.uploadImageBytes(prepared, name: name);
      } catch (e) {
        debugPrint('ImgBB échoué, fallback Firebase Storage: $e');
      }
    } else {
      debugPrint('Format non décodé en JPEG — upload Firebase sans ImgBB');
    }

    return _uploadBytesToFirebase(prepared, path, contentType: mime);
  }

  Future<String> uploadXFile(XFile file, String path) async {
    final bytes = await file.readAsBytes();
    final resolvedPath = _ensureUploadPath(path, file);
    if (_isImageUpload(resolvedPath, file)) {
      return uploadImageBytes(
        bytes,
        resolvedPath,
        contentType: file.mimeType,
      );
    }
    return uploadFileBytes(
      bytes,
      resolvedPath,
      fileName: file.name,
      contentType: file.mimeType,
    );
  }

  /// Upload un fichier image ou PDF depuis des bytes.
  Future<String> uploadFileBytes(
    Uint8List bytes,
    String path, {
    String? contentType,
    String? fileName,
    int maxSizeBytes = 10 * 1024 * 1024,
  }) async {
    if (bytes.length > maxSizeBytes && bytes.length > _maxRawUploadBytes) {
      throw Exception(
        'Le fichier est trop grand. Taille maximale: ${(maxSizeBytes / (1024 * 1024)).toStringAsFixed(0)}MB',
      );
    }

    if (_isPdfPath(path, contentType)) {
      if (kIsWeb) {
        throw Exception(
          'Les PDF ne sont pas supportés sur le web. Utilisez une photo du reçu.',
        );
      }
      try {
        return await _uploadBytesToFirebase(
          bytes,
          path,
          contentType: 'application/pdf',
        );
      } catch (e) {
        debugPrint('Upload PDF Firebase Storage échoué: $e');
        rethrow;
      }
    }

    return uploadImageBytes(bytes, path, contentType: contentType);
  }

  /// Upload depuis le filesystem natif (mobile/desktop uniquement).
  Future<String> uploadNativeFile(
    String filePath,
    String path, {
    int maxSizeBytes = 10 * 1024 * 1024,
    String? contentType,
  }) async {
    if (kIsWeb) {
      throw UnsupportedError(
        'uploadNativeFile indisponible sur le web. Utilisez uploadXFile.',
      );
    }
    final bytes = await readNativeFileBytes(filePath);
    return uploadFileBytes(
      bytes,
      path,
      contentType: contentType,
      maxSizeBytes: maxSizeBytes,
    );
  }

  /// Compatibilité pages recharge (File mobile / XFile).
  Future<String> uploadFile(
    dynamic file,
    String path, {
    int maxSizeBytes = 10 * 1024 * 1024,
    String? contentType,
  }) async {
    if (file is XFile) {
      return uploadXFile(file, path);
    }
    if (file is Uint8List) {
      return uploadFileBytes(
        file,
        path,
        contentType: contentType,
        maxSizeBytes: maxSizeBytes,
      );
    }
    try {
      final filePath = (file as dynamic).path as String?;
      if (filePath != null && filePath.isNotEmpty) {
        return await uploadNativeFile(
          filePath,
          path,
          maxSizeBytes: maxSizeBytes,
          contentType: contentType,
        );
      }
    } catch (_) {}
    throw Exception('Impossible de lire le fichier pour l\'upload.');
  }

  Future<String?> pickAndUploadImage(ImageSource source, String path) async {
    try {
      final picked = await _mediaPicker.pick(source);
      if (picked == null) return null;
      return await uploadXFile(picked.uploadFile, path);
    } catch (e) {
      throw Exception('Erreur lors de la sélection/upload: ${e.toString()}');
    }
  }

  Future<void> deleteFile(String path) async {
    try {
      final ref = _storage.ref().child(path);
      await ref.delete();
    } catch (e) {
      debugPrint('Erreur lors de la suppression: $e');
    }
  }

  Future<String> uploadClientProfilePhoto(String clientId, XFile file) async {
    return uploadXFile(file, 'clients/$clientId/profile.jpg');
  }

  Future<String> uploadDriverProfilePhoto(String driverId, XFile file) async {
    return uploadXFile(file, 'drivers/$driverId/profile.jpg');
  }

  Future<String> uploadDriverVehiclePhoto(String driverId, XFile file) async {
    return uploadXFile(file, 'drivers/$driverId/vehicle.jpg');
  }

  Future<String> uploadDriverLicensePhoto(String driverId, XFile file) async {
    return uploadXFile(file, 'drivers/$driverId/license.jpg');
  }

  Future<String> uploadDriverIdentityCardPhoto(String driverId, XFile file) async {
    return uploadXFile(file, 'drivers/$driverId/identity_card.jpg');
  }
}
