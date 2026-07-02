import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';

import '../config/imgbb_config.dart';

/// Service d'upload d'images vers ImgBB.
/// Utilisé pour : photos chauffeur, véhicule, permis, reçus NITA/AMANA, etc.
class ImgBBService {
  static const int _maxImageSizeBytes = 32 * 1024 * 1024; // 32 MB (limite ImgBB)
  static const int _maxImageSizeRecommended = 5 * 1024 * 1024; // 5 MB recommandé

  Future<String> uploadImageBytes(Uint8List bytes, {String? name}) async {
    if (!ImgBBConfig.isConfigured) {
      throw Exception(
        'Clé API ImgBB non configurée. Définissez IMGBB_API_KEY ou configurez imgbb_config.dart',
      );
    }

    if (bytes.length > _maxImageSizeBytes) {
      throw Exception(
        'L\'image dépasse 32 MB. Taille maximale ImgBB: 32 MB',
      );
    }
    if (bytes.length > _maxImageSizeRecommended) {
      debugPrint('ImgBB: image > 5 MB, compression recommandée');
    }

    final base64Image = base64Encode(bytes);
    final fileName = name ?? DateTime.now().millisecondsSinceEpoch.toString();

    final uri = Uri.parse(ImgBBConfig.uploadEndpoint).replace(
      queryParameters: {'key': ImgBBConfig.apiKey},
    );

    try {
      final response = await http.post(
        uri,
        body: {
          'image': base64Image,
          'name': fileName,
        },
      );

      if (response.statusCode != 200) {
        final body = response.body;
        throw Exception(
          'ImgBB upload failed (${response.statusCode}): $body',
        );
      }

      final json = jsonDecode(response.body) as Map<String, dynamic>;
      final success = json['success'] as bool? ?? false;
      if (!success) {
        throw Exception('ImgBB: ${json['error']?['message'] ?? response.body}');
      }

      final data = json['data'] as Map<String, dynamic>?;
      if (data == null) throw Exception('ImgBB: réponse invalide');

      final imageUrl = data['image'] is Map
          ? (data['image'] as Map)['url'] as String?
          : data['url'] as String?;
      if (imageUrl == null || imageUrl.isEmpty) {
        throw Exception('ImgBB: URL introuvable dans la réponse');
      }

      return imageUrl;
    } catch (e) {
      if (e is Exception) rethrow;
      throw Exception('Erreur ImgBB: $e');
    }
  }

  /// Upload depuis [XFile] (compatible web et mobile).
  Future<String> uploadXFile(XFile file, {String? name}) async {
    final bytes = await file.readAsBytes();
    final resolvedName = name ??
        (file.name.isNotEmpty
            ? file.name
            : DateTime.now().millisecondsSinceEpoch.toString());
    return uploadImageBytes(bytes, name: resolvedName);
  }
}
