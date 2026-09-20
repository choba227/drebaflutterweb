import 'address_voice_platform.dart';

class _UnavailableAddressVoicePlatform implements AddressVoicePlatform {
  @override
  bool get isListening => false;

  @override
  Future<bool> isAvailable() async => false;

  @override
  Future<bool> start({
    required void Function(String text, bool isFinal) onResult,
    required void Function(String message) onError,
    required void Function() onDone,
    String localeId = 'fr-FR',
  }) async {
    onError('La dictée vocale n\'est pas disponible sur cet appareil.');
    return false;
  }

  @override
  Future<void> stop() async {}

  @override
  Future<void> cancel() async {}
}

AddressVoicePlatform createAddressVoicePlatformImpl() =>
    _UnavailableAddressVoicePlatform();
