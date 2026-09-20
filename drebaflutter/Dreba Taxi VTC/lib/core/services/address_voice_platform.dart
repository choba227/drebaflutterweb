/// Backend de reconnaissance vocale (web Speech API ou speech_to_text natif).
abstract class AddressVoicePlatform {
  Future<bool> isAvailable();

  Future<bool> start({
    required void Function(String text, bool isFinal) onResult,
    required void Function(String message) onError,
    required void Function() onDone,
    String localeId = 'fr-FR',
  });

  Future<void> stop();

  Future<void> cancel();

  bool get isListening;
}
