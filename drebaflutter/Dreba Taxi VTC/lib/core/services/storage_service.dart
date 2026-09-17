import 'dart:typed_data';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart' show debugPrint, kIsWeb;
import 'package:image_picker/image_picker.dart';

import 'imgbb_service.dart';
import 'platform_file_io.dart' if (dart.library.html) 'platform_file_stub.dart';

/// Service de stockage des fichiers.
/// - Images : ImgBB sur mobile, Firebase Storage sur web (CORS navigateur)
/// - PDF (reçus OCR) → Firebase Storage sur mobile, photo requise sur web
class StorageService {
  final FirebaseStorage _storage = FirebaseStorage.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final ImgBBService _imgbb = ImgBBService();

  static const _imageExtensions = ['jpg', 'jpeg', 'png', 'gif', 'webp', 'bmp'];
  static const _pdfExtensions = ['pdf'];
  static const int _maxImageSizeBytes = 5 * 1024 * 1024; // 5 MB

  bool _isImagePath(String path, [String? contentType]) {
    if (contentType != null && contentType.toLowerCase().startsWith('image/')) {
      return true;
    }
    final ext = path.split('.').last.toLowerCase();
    return _imageExtensions.contains(ext);
  }

  bool _isPdfPath(String path, [String? contentType]) {
    if (contentType != null && contentType.toLowerCase() == 'application/pdf') {
      return true;
    }
    final ext = path.split('.').last.toLowerCase();
    return _pdfExtensions.contains(ext);
  }

  bool _looksLikeImage(XFile file) {
    final mime = file.mimeType?.toLowerCase() ?? '';
    if (mime.startsWith('image/')) return true;
    final name = file.name.toLowerCase();
    if (_imageExtensions.any((e) => name.endsWith('.$e'))) return true;
    final path = file.path.toLowerCase();
    return _imageExtensions.any((e) => path.endsWith('.$e'));
  }

  String _ensureUploadPath(String path, XFile file) {
    if (_isPdfPath(path, file.mimeType)) return path;
    if (_isImagePath(path, file.mimeType)) return path;
    final lastSegment = path.split('/').last;
    if (lastSegment.contains('.')) {
      final ext = lastSegment.split('.').last.toLowerCase();
      if (_imageExtensions.contains(ext) || _pdfExtensions.contains(ext)) {
        return path;
      }
    }
    if (_looksLikeImage(file) || !lastSegment.contains('.')) {
      return '$path.jpg';
    }
    return path;
  }

  String _contentTypeForPath(String path) {
    final ext = path.split('.').last.toLowerCase();
    return switch (ext) {
      'png' => 'image/png',
      'gif' => 'image/gif',
      'webp' => 'image/webp',
      'bmp' => 'image/bmp',
      'pdf' => 'application/pdf',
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

  Future<String> uploadImageBytes(Uint8List bytes, String path) async {
    if (bytes.isEmpty) {
      throw Exception('L\'image est vide.');
    }
    if (bytes.length > _maxImageSizeBytes) {
      throw Exception('L\'image est trop grande. Taille maximale: 5MB');
    }
    final name = path.replaceAll(RegExp(r'[/\\]'), '_');

    if (kIsWeb) {
      try {
        return await _uploadBytesToFirebase(bytes, path);
      } catch (e) {
        debugPrint('Firebase Storage web échoué, tentative ImgBB: $e');
        return _imgbb.uploadImageBytes(bytes, name: name);
      }
    }

    try {
      return await _imgbb.uploadImageBytes(bytes, name: name);
    } catch (e) {
      debugPrint('ImgBB échoué, fallback Firebase Storage: $e');
      return _uploadBytesToFirebase(bytes, path);
    }
  }

  Future<String> uploadXFile(XFile file, String path) async {
    final bytes = await file.readAsBytes();
    final resolvedPath = _ensureUploadPath(path, file);
    if (_isImagePath(resolvedPath, file.mimeType) || _looksLikeImage(file)) {
      return uploadImageBytes(bytes, resolvedPath);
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
    if (bytes.length > maxSizeBytes) {
      throw Exception(
        'Le fichier est trop grand. Taille maximale: ${(maxSizeBytes / (1024 * 1024)).toStringAsFixed(0)}MB',
      );
    }

    if (_isImagePath(path, contentType)) {
      return uploadImageBytes(bytes, path);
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

    throw Exception(
      'Type de fichier non accepté. Utilisez une image (JPG, PNG…) ou un PDF.',
    );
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
    throw Exception('Type de fichier non supporté pour l\'upload.');
  }

  Future<String?> pickAndUploadImage(ImageSource source, String path) async {
    try {
      final picker = ImagePicker();
      final image = await picker.pickImage(
        source: source,
        maxWidth: 1920,
        maxHeight: 1920,
        imageQuality: 85,
      );
      if (image == null) return null;
      return await uploadXFile(image, path);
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
