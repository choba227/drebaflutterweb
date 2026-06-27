import 'dart:io';
import 'dart:typed_data';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf_to_image_converter/pdf_to_image_converter.dart';

import 'imgbb_service.dart';

/// Service de stockage des fichiers.
/// - Images et photos (caméra, galerie, reçus photo, profil, permis, véhicule) → ImgBB
/// - Uniquement les PDF (reçus de recharge OCR) → Firebase Storage (ImgBB ne gère pas les PDF)
class StorageService {
  final FirebaseStorage _storage = FirebaseStorage.instance;
  final ImgBBService _imgbb = ImgBBService();

  static const _imageExtensions = ['jpg', 'jpeg', 'png', 'gif', 'webp', 'bmp'];
  static const _pdfExtensions = ['pdf'];
  static const int _maxImageSizeBytes = 5 * 1024 * 1024; // 5 MB

  Future<String> _uploadPdfPreviewToImgBB(File pdfFile, String path) async {
    final converter = PdfImageConverter();
    File? tempPreviewFile;
    try {
      await converter.openPdf(pdfFile.path);
      if (converter.pageCount < 1) {
        throw Exception('PDF vide ou corrompu.');
      }

      final rendered =
          await converter.renderPage(0, quality: RenderQuality.high);
      if (rendered == null || rendered.isEmpty) {
        throw Exception('Impossible de convertir le PDF en image.');
      }
      final bytes = Uint8List.fromList(rendered);

      final tmpDir = await getTemporaryDirectory();
      final tmpPath =
          '${tmpDir.path}/dreba_pdf_preview_${DateTime.now().millisecondsSinceEpoch}.png';
      tempPreviewFile = File(tmpPath);
      await tempPreviewFile.writeAsBytes(bytes, flush: true);

      final normalized = path
          .replaceAll(RegExp(r'[/\\]'), '_')
          .replaceAll(RegExp(r'\.pdf$', caseSensitive: false), '');
      return _imgbb.uploadImage(tempPreviewFile,
          name: '${normalized}_page1.png');
    } finally {
      if (converter.isOpen) {
        await converter.closePdf();
      }
      if (tempPreviewFile != null && await tempPreviewFile.exists()) {
        try {
          await tempPreviewFile.delete();
        } catch (_) {}
      }
    }
  }

  /// Vérifie si un fichier est une image (par extension)
  bool _isImageFile(File file, [String? pathHint]) {
    final path = pathHint ?? file.path;
    final ext = path.split('.').last.toLowerCase();
    return _imageExtensions.contains(ext);
  }

  /// Vérifie si un fichier est un PDF (uniquement les PDF utilisent Firebase Storage)
  bool _isPdfFile(File file, [String? pathHint]) {
    final path = pathHint ?? file.path;
    final ext = path.split('.').last.toLowerCase();
    return _pdfExtensions.contains(ext);
  }

  /// Upload une image vers ImgBB
  ///
  /// [file] : Le fichier image à uploader
  /// [path] : Chemin logique (ex: 'drivers/driverId/profile.jpg') — utilisé pour le nom
  ///
  /// Retourne l'URL de l'image sur ImgBB
  Future<String> uploadImage(File file, String path) async {
    final fileSize = await file.length();
    if (fileSize > _maxImageSizeBytes) {
      throw Exception('L\'image est trop grande. Taille maximale: 5MB');
    }

    final name = path.replaceAll(RegExp(r'[/\\]'), '_');
    return _imgbb.uploadImage(file, name: name);
  }

  /// Upload un fichier (image ou PDF).
  /// - Images (jpg, png, etc.) et photos caméra/galerie → ImgBB
  /// - Uniquement les PDF (reçus recharge OCR) → Firebase Storage
  Future<String> uploadFile(
    File file,
    String path, {
    int maxSizeBytes = 10 * 1024 * 1024,
    String? contentType,
  }) async {
    final fileSize = await file.length();
    if (fileSize > maxSizeBytes) {
      throw Exception(
        'Le fichier est trop grand. Taille maximale: ${(maxSizeBytes / (1024 * 1024)).toStringAsFixed(0)}MB',
      );
    }

    final isImage = _isImageFile(file, path) ||
        (contentType != null && contentType.toLowerCase().startsWith('image/'));
    if (isImage) {
      final name = path.replaceAll(RegExp(r'[/\\]'), '_');
      return _imgbb.uploadImage(file, name: name);
    }

    // Uniquement les PDF → Firebase Storage (recharge OCR)
    final isPdf = _isPdfFile(file, path) ||
        (contentType != null && contentType.toLowerCase() == 'application/pdf');
    if (isPdf) {
      try {
        final ref = _storage.ref().child(path);
        final metadata = SettableMetadata(contentType: 'application/pdf');
        final snapshot = await ref.putFile(file, metadata);
        return await snapshot.ref.getDownloadURL();
      } catch (e) {
        debugPrint(
          'Upload PDF Firebase Storage échoué, tentative fallback image ImgBB: $e',
        );
        try {
          return await _uploadPdfPreviewToImgBB(file, path);
        } catch (fallbackError) {
          throw Exception(
            'Erreur upload PDF (Firebase Storage) et fallback image: ${fallbackError.toString()}',
          );
        }
      }
    }

    // Autre type non géré : refusé ou fallback (on refuse pour clarté)
    throw Exception(
      'Type de fichier non accepté. Utilisez une image (JPG, PNG…) ou un PDF.',
    );
  }

  /// Upload une image depuis la galerie ou la caméra
  Future<String?> pickAndUploadImage(ImageSource source, String path) async {
    try {
      final ImagePicker picker = ImagePicker();
      final XFile? image = await picker.pickImage(
        source: source,
        maxWidth: 1920,
        maxHeight: 1920,
        imageQuality: 85,
      );

      if (image == null) return null;

      final file = File(image.path);
      return await uploadImage(file, path);
    } catch (e) {
      throw Exception('Erreur lors de la sélection/upload: ${e.toString()}');
    }
  }

  /// Supprime un fichier de Firebase Storage (uniquement les PDF y sont stockés).
  /// Les images sur ImgBB ne sont pas supprimées par cette méthode.
  Future<void> deleteFile(String path) async {
    try {
      final ref = _storage.ref().child(path);
      await ref.delete();
    } catch (e) {
      debugPrint('Erreur lors de la suppression: $e');
    }
  }

  Future<String> uploadClientProfilePhoto(String clientId, File file) async {
    return uploadImage(file, 'clients/$clientId/profile.jpg');
  }

  Future<String> uploadDriverProfilePhoto(String driverId, File file) async {
    return uploadImage(file, 'drivers/$driverId/profile.jpg');
  }

  Future<String> uploadDriverVehiclePhoto(String driverId, File file) async {
    return uploadImage(file, 'drivers/$driverId/vehicle.jpg');
  }

  /// Upload la photo du permis de conduire d'un chauffeur
  Future<String> uploadDriverLicensePhoto(String driverId, File file) async {
    return uploadImage(file, 'drivers/$driverId/license.jpg');
  }

  Future<String> uploadDriverIdentityCardPhoto(String driverId, File file) async {
    return uploadImage(file, 'drivers/$driverId/identity_card.jpg');
  }
}
