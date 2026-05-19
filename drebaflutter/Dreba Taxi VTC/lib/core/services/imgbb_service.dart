import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:http/http.dart' as http;

import '../config/imgbb_config.dart';

/// Service d'upload d'images vers ImgBB.
/// Utilisé pour : photos chauffeur, véhicule, permis, reçus NITA/AMANA, etc.
class ImgBBService {
  static const int _maxImageSizeBytes = 32 * 1024 * 1024; // 32 MB (limite ImgBB)
  static const int _maxImageSizeRecommended = 5 * 1024 * 1024; // 5 MB recommandé

  /// Upload une image vers ImgBB.
  ///
  /// [file] : Le fichier image (JPEG, PNG, GIF, WebP, etc.)
  /// [name] : Nom optionnel pour l'image (sert de préfixe dans le chemin)
  ///
  /// Retourne l'URL directe de l'image (data.image.url dans la réponse ImgBB).
  Future<String> uploadImage(File file, {String? name}) async {
    if (!ImgBBConfig.isConfigured) {
      throw Exception(
        'Clé API ImgBB non configurée. Définissez IMGBB_API_KEY ou configurez imgbb_config.dart',
      );
    }

    final fileSize = await file.length();
    if (fileSize > _maxImageSizeBytes) {
      throw Exception(
        'L\'image dépasse 32 MB. Taille maximale ImgBB: 32 MB',
      );
    }
    if (fileSize > _maxImageSizeRecommended) {
      debugPrint('ImgBB: image > 5 MB, compression recommandée');
    }

    final bytes = await file.readAsBytes();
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

      // URL directe de l'image (permanente)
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
}
