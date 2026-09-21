import 'package:dreba_taxi_vtc/core/services/address_voice_input_service.dart';
import 'package:dreba_taxi_vtc/core/services/address_voice_platform.dart';
import 'package:dreba_taxi_vtc/features/reservation/presentation/widgets/address_capture_copy.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeVoicePlatform implements AddressVoicePlatform {
  bool available;
  bool listening = false;
  String? lastLocale;
  void Function(String text, bool isFinal)? onResult;
  void Function(String message)? onError;
  void Function()? onDone;

  _FakeVoicePlatform({this.available = true});

  @override
  bool get isListening => listening;

  @override
  Future<bool> isAvailable() async => available;

  @override
  Future<bool> start({
    required void Function(String text, bool isFinal) onResult,
    required void Function(String message) onError,
    required void Function() onDone,
    String localeId = 'fr-FR',
  }) async {
    if (!available) {
      onError('unavailable');
      return false;
    }
    this.onResult = onResult;
    this.onError = onError;
    this.onDone = onDone;
    lastLocale = localeId;
    listening = true;
    return true;
  }

  @override
  Future<void> stop() async {
    listening = false;
    onDone?.call();
  }

  @override
  Future<void> cancel() async {
    listening = false;
  }

  void emit(String text, {bool isFinal = false}) =>
      onResult?.call(text, isFinal);
}

void main() {
  group('normalizeVoiceQuery', () {
    test('nettoie ponctuation et espaces', () {
      expect(normalizeVoiceQuery('  Grand marché !!  '), 'Grand marché');
      expect(normalizeVoiceQuery('Katako…'), 'Katako');
      expect(
        normalizeVoiceQuery('Place du\u00A0petit\u00A0marché.'),
        'Place du petit marché',
      );
    });
  });

  group('isMyPositionVoiceCommand', () {
    test('reconnaît les variantes orales', () {
      expect(isMyPositionVoiceCommand('Ma position'), isTrue);
      expect(isMyPositionVoiceCommand('ma position actuelle !'), isTrue);
      expect(isMyPositionVoiceCommand('Ici'), isTrue);
      expect(isMyPositionVoiceCommand('là où je suis'), isTrue);
      expect(isMyPositionVoiceCommand('prenez-moi ici'), isTrue);
      expect(isMyPositionVoiceCommand('GPS'), isTrue);
    });

    test('rejette une adresse normale', () {
      expect(isMyPositionVoiceCommand('Grand marché'), isFalse);
      expect(isMyPositionVoiceCommand('ma maison'), isFalse);
    });
  });

  group('AddressVoiceInputService', () {
    test('transmet le texte normalisé et ignore le vide', () async {
      final fake = _FakeVoicePlatform();
      final service = AddressVoiceInputService(platform: fake);
      final received = <(String, bool)>[];

      final started = await service.start(
        onResult: (text, isFinal) => received.add((text, isFinal)),
        onError: (_) {},
        onDone: () {},
      );
      expect(started, isTrue);
      expect(service.isListening, isTrue);

      fake.emit('  Boulevard Mali Béro ! ', isFinal: true);
      fake.emit('   ');
      expect(received, [('Boulevard Mali Béro', true)]);

      await service.stop();
      expect(service.isListening, isFalse);
    });

    test('signale une plateforme indisponible', () async {
      final fake = _FakeVoicePlatform(available: false);
      final service = AddressVoiceInputService(platform: fake);
      var error = '';
      final started = await service.start(
        onResult: (_, _) {},
        onError: (m) => error = m,
        onDone: () {},
      );
      expect(started, isFalse);
      expect(error, 'unavailable');
    });
  });

  group('AddressCaptureCopy', () {
    test('textes pickup vs destination', () {
      expect(AddressCaptureCopy.title(AddressCapturePhase.pickup), isEmpty);
      expect(AddressCaptureCopy.subtitle(AddressCapturePhase.pickup), isEmpty);
      expect(
        AddressCaptureCopy.title(AddressCapturePhase.destination),
        'Où allez-vous ?',
      );
      expect(
        AddressCaptureCopy.continueLabel(AddressCapturePhase.pickup),
        'Choisir ma destination',
      );
      expect(
        AddressCaptureCopy.continueLabel(AddressCapturePhase.destination),
        "Voir l'estimation",
      );
      expect(
        AddressCaptureCopy.pickupSummary('Grand Marché'),
        'Prise en charge · Grand Marché',
      );
      expect(
        AddressCaptureCopy.subtitle(AddressCapturePhase.destination),
        isEmpty,
      );
    });
  });
}
