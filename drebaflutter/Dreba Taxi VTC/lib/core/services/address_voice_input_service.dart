import 'address_voice_factory.dart';
import 'address_voice_platform.dart';

/// Normalise une transcription vocale avant la recherche d'adresse.
String normalizeVoiceQuery(String raw) {
  var text = raw.replaceAll('\u00A0', ' ').trim();
  text = text.replaceAll(RegExp(r'\s+'), ' ');
  text = text.replaceAll(RegExp(r'[.!?…,;:]+$'), '').trim();
  return text;
}

/// « Ma position » et variantes orales fréquentes (FR / zarma léger).
bool isMyPositionVoiceCommand(String raw) {
  final n = _foldFr(normalizeVoiceQuery(raw));
  if (n.isEmpty) return false;
  const exact = <String>{
    'ma position',
    'ma localisation',
    'ici',
    'la ou je suis',
    'ou je suis',
    'ma position actuelle',
    'prendre ici',
    'prenez moi ici',
    'prends moi ici',
  };
  if (exact.contains(n)) return true;
  if (n.startsWith('ma position') || n == 'gps') return true;
  if (n.length <= 28 &&
      (n.contains('ou je suis') ||
          n.contains('prenez moi ici') ||
          n.contains('prends moi ici'))) {
    return true;
  }
  return false;
}

String _foldFr(String input) {
  return input
      .toLowerCase()
      .replaceAll('é', 'e')
      .replaceAll('è', 'e')
      .replaceAll('ê', 'e')
      .replaceAll('ë', 'e')
      .replaceAll('à', 'a')
      .replaceAll('â', 'a')
      .replaceAll('ù', 'u')
      .replaceAll('û', 'u')
      .replaceAll('ô', 'o')
      .replaceAll('î', 'i')
      .replaceAll('ï', 'i')
      .replaceAll('ç', 'c')
      .replaceAll("'", ' ')
      .replaceAll('’', ' ')
      .replaceAll('-', ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
}

/// Orchestrateur : micro → texte propre → recherche d'adresse existante.
class AddressVoiceInputService {
  AddressVoiceInputService({AddressVoicePlatform? platform})
      : _platform = platform ?? createAddressVoicePlatform();

  final AddressVoicePlatform _platform;

  bool get isListening => _platform.isListening;

  Future<bool> isAvailable() => _platform.isAvailable();

  Future<bool> start({
    required void Function(String text, bool isFinal) onResult,
    required void Function(String message) onError,
    required void Function() onDone,
    String localeId = 'fr-FR',
  }) {
    return _platform.start(
      onResult: (text, isFinal) {
        final clean = normalizeVoiceQuery(text);
        if (clean.isEmpty) return;
        onResult(clean, isFinal);
      },
      onError: (message) {
        if (message.trim().isEmpty) return;
        onError(message);
      },
      onDone: onDone,
      localeId: localeId,
    );
  }

  Future<void> stop() => _platform.stop();

  Future<void> cancel() => _platform.cancel();
}
