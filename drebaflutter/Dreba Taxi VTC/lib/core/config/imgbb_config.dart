/// Configuration ImgBB pour le stockage des photos.
/// Obtenir une clé API gratuite : https://imgbb.com/ → Compte → API
class ImgBBConfig {
  /// Clé API ImgBB (requise pour les uploads).
  /// Remplacez par votre clé depuis https://imgbb.com/
  static const String apiKey = String.fromEnvironment(
    'IMGBB_API_KEY',
    defaultValue: _defaultApiKey,
  );

  /// Clé par défaut (ou --dart-define=IMGBB_API_KEY=xxx pour override)
  static const String _defaultApiKey = '6df0228a20aa1ec1b0b97959844c46e9';

  static const String uploadEndpoint = 'https://api.imgbb.com/1/upload';

  static bool get isConfigured => apiKey.isNotEmpty;
}
