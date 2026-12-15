import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Фоновая музыка тренировки. Свой плеер, отдельный от голосовых в чате.
/// Любая ошибка плагина (тесты, веб без звука) молча игнорируется:
/// тренировка не должна зависеть от музыки.
class WorkoutMusic extends ChangeNotifier {
  WorkoutMusic({this.asset = 'music/workout_music.m4a'});

  static const _prefKey = 'workout.music_on';
  static const double _volumeWork = 0.8;
  static const double _volumeRest = 0.35;

  final String asset;
  AudioPlayer? _player;
  bool _enabled = true;
  bool _started = false;
  bool _wantPlaying = false;
  bool _disposed = false;

  /// Что плееру уже сказали. Раннер дёргает setActive каждую секунду,
  /// а плагину команды нужны только при смене состояния.
  bool? _appliedActive;
  bool _appliedRest = false;

  bool get enabled => _enabled;

  Future<void> init() async {
    try {
      final p = await SharedPreferences.getInstance();
      _enabled = p.getBool(_prefKey) ?? true;
    } catch (_) {}
    if (!_disposed) notifyListeners();
  }

  AudioPlayer? _ensure() {
    if (_player != null) return _player;
    try {
      final p = AudioPlayer();
      p.setReleaseMode(ReleaseMode.loop).catchError((_) {});
      // Музыка не должна глушить и не должна ловить фокус навсегда.
      p
          .setAudioContext(
            AudioContext(
              android: const AudioContextAndroid(
                contentType: AndroidContentType.music,
                usageType: AndroidUsageType.media,
                audioFocus: AndroidAudioFocus.gain,
              ),
              iOS: AudioContextIOS(category: AVAudioSessionCategory.playback),
            ),
          )
          .catchError((_) {});
      _player = p;
    } catch (_) {
      _player = null;
    }
    return _player;
  }

  /// Нужна ли сейчас музыка (идёт упражнение/отдых, не пауза).
  Future<void> setActive(bool active, {bool rest = false}) async {
    _wantPlaying = active;
    if (!_enabled) return;
    if (_appliedActive == active && (!active || _appliedRest == rest)) return;
    final volumeOnly = active && _appliedActive == true;
    _appliedActive = active;
    _appliedRest = rest;
    await applyToPlayer(active, rest, volumeOnly);
  }

  /// Единственное место, где плагину уходят команды. Вызывается только
  /// при смене состояния. В тестах подменяется.
  @protected
  Future<void> applyToPlayer(bool active, bool rest, bool volumeOnly) async {
    try {
      if (!active) {
        await _player?.pause();
        return;
      }
      final p = _ensure();
      if (p == null) return;
      await p.setVolume(rest ? _volumeRest : _volumeWork);
      if (volumeOnly && _started) return;
      if (_started) {
        await p.resume();
      } else {
        _started = true;
        await p.play(AssetSource(asset),
            volume: rest ? _volumeRest : _volumeWork);
      }
    } catch (e) {
      if (kDebugMode) debugPrint('Music error: $e');
    }
  }

  Future<void> toggle() async {
    _enabled = !_enabled;
    _appliedActive = null;
    notifyListeners();
    try {
      final p = await SharedPreferences.getInstance();
      await p.setBool(_prefKey, _enabled);
    } catch (_) {}
    if (_enabled) {
      await setActive(_wantPlaying);
    } else {
      try {
        await _player?.pause();
      } catch (_) {}
    }
  }

  Future<void> stop() async {
    _wantPlaying = false;
    _appliedActive = null;
    try {
      await _player?.stop();
    } catch (_) {}
    _started = false;
  }

  @override
  void dispose() {
    _disposed = true;
    final p = _player;
    _player = null;
    if (p != null) {
      p.stop().catchError((_) {}).whenComplete(() => p.dispose());
    }
    super.dispose();
  }
}
