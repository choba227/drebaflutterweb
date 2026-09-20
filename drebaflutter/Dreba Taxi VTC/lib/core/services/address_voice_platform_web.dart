import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'address_voice_platform.dart';

/// Web Speech API (Chrome / Edge / Safari) — dictée d'adresse en français.
class WebAddressVoicePlatform implements AddressVoicePlatform {
  JSObject? _recognition;
  bool _listening = false;
  void Function()? _onDone;
  Timer? _safetyTimer;

  @override
  bool get isListening => _listening;

  JSFunction? get _ctor {
    final speech = _window.getProperty<JSAny?>('SpeechRecognition'.toJS);
    if (speech != null) return speech as JSFunction;
    final webkit = _window.getProperty<JSAny?>('webkitSpeechRecognition'.toJS);
    if (webkit != null) return webkit as JSFunction;
    return null;
  }

  @override
  Future<bool> isAvailable() async => _ctor != null;

  @override
  Future<bool> start({
    required void Function(String text, bool isFinal) onResult,
    required void Function(String message) onError,
    required void Function() onDone,
    String localeId = 'fr-FR',
  }) async {
    final ctor = _ctor;
    if (ctor == null) {
      onError(
        'La dictée n\'est pas disponible sur ce navigateur. '
        'Utilisez Chrome ou saisissez l\'adresse.',
      );
      return false;
    }

    await stop();
    _onDone = onDone;

    final rec = ctor.callAsConstructor<JSObject>();
    rec.setProperty('lang'.toJS, localeId.toJS);
    rec.setProperty('interimResults'.toJS, true.toJS);
    rec.setProperty('continuous'.toJS, false.toJS);
    rec.setProperty('maxAlternatives'.toJS, 3.toJS);

    rec.setProperty(
      'onresult'.toJS,
      ((JSObject event) {
        final parsed = _bestTranscript(event);
        if (parsed == null) return;
        onResult(parsed.$1, parsed.$2);
      }).toJS,
    );

    rec.setProperty(
      'onerror'.toJS,
      ((JSObject event) {
        final raw = event.getProperty<JSAny?>('error'.toJS);
        final code = _jsString(raw);
        onError(_humanError(code));
        _finish();
      }).toJS,
    );

    rec.setProperty(
      'onend'.toJS,
      (() {
        _finish();
      }).toJS,
    );

    rec.setProperty(
      'onnomatch'.toJS,
      (() {
        onError('Adresse non reconnue. Réessayez ou saisissez-la.');
      }).toJS,
    );

    try {
      rec.callMethod('start'.toJS);
      _recognition = rec;
      _listening = true;
      _safetyTimer?.cancel();
      _safetyTimer = Timer(const Duration(seconds: 14), () {
        if (_listening) unawaited(stop());
      });
      return true;
    } catch (_) {
      onError('Impossible de démarrer le micro. Vérifiez l\'autorisation.');
      _finish();
      return false;
    }
  }

  @override
  Future<void> stop() async {
    final rec = _recognition;
    if (rec == null) {
      _finish();
      return;
    }
    try {
      rec.callMethod('stop'.toJS);
    } catch (_) {
      _finish();
    }
  }

  @override
  Future<void> cancel() async {
    final rec = _recognition;
    if (rec == null) {
      _finish(notify: false);
      return;
    }
    try {
      rec.callMethod('abort'.toJS);
    } catch (_) {}
    _finish(notify: false);
  }

  void _finish({bool notify = true}) {
    _safetyTimer?.cancel();
    _safetyTimer = null;
    _recognition = null;
    final wasListening = _listening;
    _listening = false;
    final done = _onDone;
    _onDone = null;
    if (notify && wasListening) done?.call();
  }

  /// Retourne (transcript, isFinal) du meilleur alternative.
  static (String, bool)? _bestTranscript(JSObject event) {
    final results = event.getProperty<JSObject?>('results'.toJS);
    if (results == null) return null;
    final length = _jsInt(results.getProperty<JSAny?>('length'.toJS));
    if (length <= 0) return null;

    var combined = StringBuffer();
    var anyFinal = false;
    var bestAlt = '';
    var bestConf = -1.0;

    for (var i = 0; i < length; i++) {
      final result = results.getProperty<JSObject?>(i.toJS);
      if (result == null) continue;
      final isFinal = result.getProperty<JSAny?>('isFinal'.toJS);
      final finalFlag = _jsBool(isFinal);
      if (finalFlag) anyFinal = true;

      final altCount = _jsInt(result.getProperty<JSAny?>('length'.toJS));
      for (var a = 0; a < altCount && a < 3; a++) {
        final alt = result.getProperty<JSObject?>(a.toJS);
        if (alt == null) continue;
        final transcript = _jsString(alt.getProperty<JSAny?>('transcript'.toJS));
        final conf = _jsDouble(alt.getProperty<JSAny?>('confidence'.toJS));
        if (a == 0) combined.write(transcript);
        if (conf > bestConf && transcript.trim().isNotEmpty) {
          bestConf = conf;
          bestAlt = transcript;
        }
      }
    }

    final text = combined.toString().trim().isNotEmpty
        ? combined.toString()
        : bestAlt;
    if (text.trim().isEmpty) return null;
    return (text, anyFinal);
  }

  static int _jsInt(JSAny? value) {
    if (value != null && value.isA<JSNumber>()) {
      return (value as JSNumber).toDartInt;
    }
    return 0;
  }

  static double _jsDouble(JSAny? value) {
    if (value != null && value.isA<JSNumber>()) {
      return (value as JSNumber).toDartDouble;
    }
    return 0;
  }

  static bool _jsBool(JSAny? value) {
    if (value != null && value.isA<JSBoolean>()) {
      return (value as JSBoolean).toDart;
    }
    return false;
  }

  static String _jsString(JSAny? value) {
    if (value == null) return '';
    if (value.isA<JSString>()) return (value as JSString).toDart;
    return value.toString();
  }

  static String _humanError(String code) {
    switch (code) {
      case 'not-allowed':
      case 'service-not-allowed':
        return 'Autorisez le micro pour dicter votre adresse.';
      case 'no-speech':
        return 'Rien n\'a été entendu. Réessayez près du micro.';
      case 'audio-capture':
        return 'Aucun micro détecté.';
      case 'network':
        return 'Dictée indisponible (réseau). Saisissez l\'adresse.';
      case 'aborted':
        return '';
      default:
        return 'Dictée interrompue. Réessayez ou saisissez l\'adresse.';
    }
  }
}

@JS('window')
external JSObject get _window;

AddressVoicePlatform createAddressVoicePlatformImpl() =>
    WebAddressVoicePlatform();
