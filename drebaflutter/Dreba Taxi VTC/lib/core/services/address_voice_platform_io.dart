import 'dart:async';

import 'package:permission_handler/permission_handler.dart';
import 'package:speech_to_text/speech_to_text.dart';

import 'address_voice_platform.dart';

/// Dictée native Android / iOS via le moteur de reconnaissance du système.
class IoAddressVoicePlatform implements AddressVoicePlatform {
  final SpeechToText _stt = SpeechToText();
  bool _initialized = false;
  bool _available = false;
  bool _listening = false;
  void Function()? _onDone;
  void Function(String message)? _onError;

  @override
  bool get isListening => _listening || _stt.isListening;

  @override
  Future<bool> isAvailable() async {
    if (_initialized) return _available;
    try {
      _available = await _stt.initialize(
        onError: (error) {
          final msg = _humanError(error.errorMsg);
          if (msg.isNotEmpty) _onError?.call(msg);
          _listening = false;
          _onDone?.call();
        },
        onStatus: (status) {
          if (status == 'done' || status == 'notListening') {
            _listening = false;
            _onDone?.call();
          }
        },
      );
      _initialized = true;
      return _available;
    } catch (_) {
      _initialized = true;
      _available = false;
      return false;
    }
  }

  @override
  Future<bool> start({
    required void Function(String text, bool isFinal) onResult,
    required void Function(String message) onError,
    required void Function() onDone,
    String localeId = 'fr-FR',
  }) async {
    _onError = onError;
    _onDone = onDone;

    final mic = await Permission.microphone.request();
    if (!mic.isGranted) {
      onError('Autorisez le micro pour dicter votre adresse.');
      return false;
    }

    if (!await isAvailable()) {
      onError('La dictée vocale n\'est pas disponible sur cet appareil.');
      return false;
    }

    if (_stt.isListening) {
      await _stt.stop();
    }

    final locale = await _resolveLocale(localeId);
    try {
      await _stt.listen(
        onResult: (result) {
          final text = result.recognizedWords.trim();
          if (text.isEmpty) return;
          onResult(text, result.finalResult);
        },
        listenOptions: SpeechListenOptions(
          localeId: locale,
          listenFor: const Duration(seconds: 12),
          pauseFor: const Duration(seconds: 3),
          partialResults: true,
          cancelOnError: true,
          listenMode: ListenMode.dictation,
          autoPunctuation: false,
          contextualPhrases: const [
            'Niamey',
            'Grand Marché',
            'Katako',
            'Plateau',
            'Yantala',
            'Ma position',
            'Maison',
            'Travail',
          ],
        ),
      );
      _listening = true;
      return true;
    } catch (_) {
      onError('Impossible de démarrer le micro. Réessayez.');
      _listening = false;
      return false;
    }
  }

  Future<String> _resolveLocale(String preferred) async {
    try {
      final locales = await _stt.locales();
      final wanted = preferred.replaceAll('-', '_').toLowerCase();
      for (final locale in locales) {
        if (locale.localeId.toLowerCase() == wanted) return locale.localeId;
      }
      for (final locale in locales) {
        if (locale.localeId.toLowerCase().startsWith('fr')) {
          return locale.localeId;
        }
      }
    } catch (_) {}
    return preferred.replaceAll('-', '_');
  }

  @override
  Future<void> stop() async {
    try {
      await _stt.stop();
    } catch (_) {}
    _listening = false;
  }

  @override
  Future<void> cancel() async {
    try {
      await _stt.cancel();
    } catch (_) {}
    _listening = false;
  }

  static String _humanError(String code) {
    final lower = code.toLowerCase();
    if (lower.contains('not-allowed') ||
        lower.contains('permission') ||
        lower.contains('denied')) {
      return 'Autorisez le micro pour dicter votre adresse.';
    }
    if (lower.contains('no-speech') || lower.contains('speech_timeout')) {
      return 'Rien n\'a été entendu. Réessayez près du micro.';
    }
    if (lower.contains('network')) {
      return 'Dictée indisponible (réseau). Saisissez l\'adresse.';
    }
    if (lower.contains('error_busy') || lower.contains('already')) {
      return '';
    }
    return 'Dictée interrompue. Réessayez ou saisissez l\'adresse.';
  }
}

AddressVoicePlatform createAddressVoicePlatformImpl() =>
    IoAddressVoicePlatform();
