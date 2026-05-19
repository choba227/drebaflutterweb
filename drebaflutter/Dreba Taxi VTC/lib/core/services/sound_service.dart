import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';

/// Service de gestion des sonneries DREBA — Pack unique et élégant.
/// Trois sons uniquement : taxi arrivé, destination atteinte, notification arrière-plan.
class SoundService {
  static final SoundService _instance = SoundService._internal();
  factory SoundService() => _instance;

  SoundService._internal() {
    AudioCache.instance.prefix = '';
  }

  final AudioPlayer _player = AudioPlayer();
  bool _isEnabled = true;

  void setEnabled(bool enabled) {
    _isEnabled = enabled;
  }

  bool get isEnabled => _isEnabled;

  Future<void> _playSound(String assetPath, {bool loop = false}) async {
    if (!_isEnabled) return;
    try {
      await _player.stop();
      await _player.setReleaseMode(loop ? ReleaseMode.loop : ReleaseMode.release);
      await _player.setPlayerMode(PlayerMode.mediaPlayer);
      await _player.setVolume(1.0);
      await _player.play(AssetSource(assetPath));
    } catch (e) {
      if (kDebugMode) {
        debugPrint('SoundService: erreur lecture $assetPath: $e');
      }
    }
  }

  Future<void> stop() async {
    try {
      await _player.stop();
    } catch (e) {
      if (kDebugMode) debugPrint('SoundService: erreur arrêt: $e');
    }
  }

  /// Taxi arrivé au point de prise en charge — élégant, prestance, luxe, moderne.
  Future<void> playTaxiArrived() async {
    await _playSound('sonneries/dreba_taxi_arrived.mp3');
  }

  /// Arrivée à la destination finale.
  Future<void> playArrivedAtDestination() async {
    await _playSound('sonneries/dreba_destination_arrived.mp3');
  }

  /// Son des notifications en arrière-plan (utilisé par NotificationService pour le canal Android).
  Future<void> playNotificationBackground() async {
    await _playSound('sonneries/dreba_notification.mp3');
  }

  /// Son de recharge réussie.
  Future<void> playRechargeSuccess() async {
    await _playSound('sonneries/recharge_successful.mp3');
  }

  void dispose() {
    _player.dispose();
  }
}
