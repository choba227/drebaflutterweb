/// Configuration ImgBB pour le stockage des photos.
/// Obtenir une clé API gratuite : https://imgbb.com/ → Compte → API
///
/// Aucune clé en dur ici (règle sécurité du projet — voir SECURITE.md) :
/// - Dev local : créer `dart_define.json` (voir `dart_define.example.json`)
///   puis lancer avec `--dart-define-from-file=dart_define.json`.
/// - CI/CD : définir la variable d'environnement `IMGBB_API_KEY` et la
///   passer en `--dart-define` au build.
class ImgBBConfig {
  /// Vide si `IMGBB_API_KEY` n'est pas fourni au build/run.
  static const String apiKey = String.fromEnvironment('IMGBB_API_KEY');

  static const String uploadEndpoint = 'https://api.imgbb.com/1/upload';

  static bool get isConfigured => apiKey.isNotEmpty;
}
