import 'dart:async';
import 'dart:io' show Platform;

import 'package:flame_audio/flame_audio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:shared_preferences/shared_preferences.dart';

import '../constants.dart';
import 'sound_effect_pool.dart';

/// Quản lý cài đặt bật/tắt và âm lượng Nhạc nền (BGM) & Hiệu ứng âm thanh (SFX)
class AudioSettingsService extends ChangeNotifier with WidgetsBindingObserver {
  AudioSettingsService._()
    : _poolFactory = _createSfxPool,
      _allowAudioInTests = false;

  @visibleForTesting
  AudioSettingsService.forTesting(this._poolFactory)
    : _allowAudioInTests = true;

  static final AudioSettingsService instance = AudioSettingsService._();

  static const String _musicEnabledKey = 'huit_audio_music_enabled';
  static const String _sfxEnabledKey = 'huit_audio_sfx_enabled';
  static const String _musicVolumeKey = 'huit_audio_music_volume';
  static const String _sfxVolumeKey = 'huit_audio_sfx_volume';

  bool _musicEnabled = true;
  bool _sfxEnabled = true;
  double _musicVolume = 0.65;
  double _sfxVolume = 0.85;
  bool _initialized = false;
  bool _bgmStarted = false;
  bool _bossBgmActive = false;
  String _currentBgmFile = GameConstants.bgmBossAudio;
  int _lastShootSfxMs = 0;
  int _lastHitSfxMs = 0;
  int _lastPickupSfxMs = 0;
  final Future<SoundEffectPool> Function(String) _poolFactory;
  final bool _allowAudioInTests;
  final Map<String, SoundEffectPool> _sfxPools = {};
  final Set<String> _failedSfx = {};
  final Set<String> _startingSfx = {};
  final Set<Future<void>> _pendingSfx = {};
  Future<void>? _initialization;
  Future<void>? _preparingSfx;
  Future<void>? _releasingSfx;
  bool _sfxSuspended = false;
  bool _disposed = false;
  int _sfxGeneration = 0;

  static const sfxFiles = [
    GameConstants.sfxShootAudio,
    GameConstants.sfxDashAudio,
    GameConstants.sfxUiAudio,
    GameConstants.sfxLaserAudio,
    GameConstants.sfxUsbAudio,
    GameConstants.sfxBobaAudio,
    GameConstants.sfxMeleeAudio,
    GameConstants.sfxLightningAudio,
    GameConstants.sfxExplosionAudio,
    GameConstants.sfxSkillAudio,
    GameConstants.sfxPickupAudio,
    GameConstants.sfxHitAudio,
    GameConstants.sfxPlayerHurtAudio,
    GameConstants.sfxVictoryAudio,
    GameConstants.sfxGameoverAudio,
    GameConstants.sfxBuffReadyAudio,
  ];

  bool get musicEnabled => _musicEnabled;
  bool get sfxEnabled => _sfxEnabled;
  double get musicVolume => _musicVolume;
  double get sfxVolume => _sfxVolume;

  double get effectiveMusicVolume => _musicEnabled ? _musicVolume : 0.0;
  double get effectiveSfxVolume => _sfxEnabled ? _sfxVolume : 0.0;

  bool get _isTestEnvironment =>
      !_allowAudioInTests &&
      !kIsWeb &&
      Platform.environment.containsKey('FLUTTER_TEST');

  Future<void> init() => _initialization ??= _initialize();

  Future<void> _initialize() async {
    _initialized = true;
    WidgetsBinding.instance.addObserver(this);
    try {
      final prefs = await SharedPreferences.getInstance();
      _musicEnabled = prefs.getBool(_musicEnabledKey) ?? true;
      _sfxEnabled = prefs.getBool(_sfxEnabledKey) ?? true;
      _musicVolume = (prefs.getDouble(_musicVolumeKey) ?? 0.65).clamp(0.0, 1.0);
      _sfxVolume = (prefs.getDouble(_sfxVolumeKey) ?? 0.85).clamp(0.0, 1.0);
      notifyListeners();
    } catch (_) {
      // An toàn khi chạy trong môi trường test không mock SharedPreferences
    }
    await prepareSfx();
  }

  static Future<SoundEffectPool> _createSfxPool(String file) async {
    final bytes = await rootBundle.load('assets/audio/$file');
    return SoundEffectPool.create(
      file: file,
      duration: SoundEffectPool.wavDuration(bytes),
      maxVoices: file == GameConstants.sfxShootAudio
          ? 3
          : (file == GameConstants.sfxUiAudio ||
                    file == GameConstants.sfxDashAudio
                ? 1
                : 2),
    );
  }

  /// Nạp trước một lần; các lần gọi đồng thời dùng chung cùng một Future.
  Future<void> prepareSfx() async {
    await _releasingSfx;
    if (_disposed || _isTestEnvironment || _sfxSuspended || !_sfxEnabled) {
      return;
    }
    await (_preparingSfx ??= _loadSfxPools().whenComplete(() {
      _preparingSfx = null;
    }));
  }

  Future<void> _loadSfxPools() async {
    for (final file in sfxFiles) {
      if (_sfxPools.containsKey(file) || _failedSfx.contains(file)) continue;
      try {
        _sfxPools[file] = await _poolFactory(file);
      } catch (error) {
        _failedSfx.add(file); // Chỉ thử lại khi khởi tạo phiên âm thanh mới.
        debugPrint('Cannot prepare SFX $file: $error');
      }
    }
  }

  Future<void> releaseSfx() {
    _sfxGeneration++;
    return _releasingSfx ??= _releaseSfxPools().whenComplete(() {
      _releasingSfx = null;
    });
  }

  Future<void> _releaseSfxPools() async {
    await _preparingSfx;
    await Future.wait(_pendingSfx.toList());
    final pools = _sfxPools.values.toList();
    _sfxPools.clear();
    _failedSfx.clear();
    for (final pool in pools) {
      try {
        await pool.dispose();
      } catch (error) {
        debugPrint('Cannot dispose SFX pool: $error');
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Bảng thông báo chỉ làm mất tiêu điểm; vẫn giữ nhạc và pool âm thanh.
    if (state == AppLifecycleState.inactive) return;
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      if (_sfxSuspended) return;
      _sfxSuspended = true;
      unawaited(releaseSfx());
      if (_bgmStarted) unawaited(FlameAudio.bgm.pause());
    } else if (state == AppLifecycleState.resumed) {
      _sfxSuspended = false;
      unawaited(prepareSfx());
      if (_bgmStarted) unawaited(ensureBgmPlaying());
    }
  }

  @override
  void dispose() {
    _disposed = true;
    if (_initialized) WidgetsBinding.instance.removeObserver(this);
    unawaited(releaseSfx());
    super.dispose();
  }

  /// Stop audio before closing Android's activity, without changing saved settings.
  Future<void> suspendForExit() async {
    _sfxSuspended = true;
    await releaseSfx();
    if (_isTestEnvironment) return;
    try {
      await FlameAudio.bgm.pause();
    } catch (_) {}
  }

  Future<void> ensureBgmPlaying() async {
    await init();
    // Chỉ phát nhạc nền khi đang ở pha đánh Boss
    if (!_bossBgmActive ||
        _isTestEnvironment ||
        _sfxSuspended ||
        !_musicEnabled ||
        _musicVolume <= 0.0) {
      return;
    }
    try {
      await FlameAudio.bgm.initialize();
      // Service này quản lý vòng đời chung. Bgm mặc định dừng cả ở inactive.
      WidgetsBinding.instance.removeObserver(FlameAudio.bgm);
      // BGM has no progress/seek UI; avoid a native position request every frame.
      FlameAudio.bgm.audioPlayer.positionUpdater = null;
      if (!_bgmStarted) {
        _bgmStarted = true;
        await FlameAudio.bgm.play(
          GameConstants.bgmBossAudio,
          volume: _musicVolume,
        );
      } else {
        await FlameAudio.bgm.audioPlayer.setVolume(_musicVolume);
        await FlameAudio.bgm.resume();
      }
    } catch (_) {}
  }

  /// Chỉ bật nhạc nền khi vào pha Boss; mọi thời điểm khác tắt hẳn nhạc nền
  Future<void> switchBgm(String file) async {
    final wantsBoss = file == GameConstants.bgmBossAudio;
    _bossBgmActive = wantsBoss;
    _currentBgmFile = GameConstants.bgmBossAudio;
    await init();
    if (_isTestEnvironment) return;
    if (!wantsBoss) {
      _bgmStarted = false;
      try {
        await FlameAudio.bgm.stop();
      } catch (_) {}
      return;
    }
    if (_sfxSuspended || !_musicEnabled || _musicVolume <= 0.0) {
      return;
    }
    try {
      await FlameAudio.bgm.initialize();
      WidgetsBinding.instance.removeObserver(FlameAudio.bgm);
      FlameAudio.bgm.audioPlayer.positionUpdater = null;
      _bgmStarted = true;
      await FlameAudio.bgm.play(_currentBgmFile, volume: _musicVolume);
    } catch (_) {}
  }

  Future<void> setMusicEnabled(bool enabled) async {
    _musicEnabled = enabled;
    notifyListeners();
    await _savePrefBool(_musicEnabledKey, enabled);
    if (_isTestEnvironment) {
      return;
    }
    try {
      if (!enabled) {
        await FlameAudio.bgm.pause();
      } else {
        await ensureBgmPlaying();
      }
    } catch (_) {}
  }

  Future<void> setSfxEnabled(bool enabled) async {
    _sfxEnabled = enabled;
    notifyListeners();
    await _savePrefBool(_sfxEnabledKey, enabled);
    if (enabled) await prepareSfx();
  }

  Future<void> setMusicVolume(double volume) async {
    _musicVolume = volume.clamp(0.0, 1.0);
    if (_musicVolume > 0 && !_musicEnabled) {
      _musicEnabled = true;
      await _savePrefBool(_musicEnabledKey, true);
    }
    notifyListeners();
    await _savePrefDouble(_musicVolumeKey, _musicVolume);
    if (_isTestEnvironment) {
      return;
    }
    try {
      if (_bgmStarted && _bossBgmActive) {
        await FlameAudio.bgm.audioPlayer.setVolume(effectiveMusicVolume);
        if (_musicVolume <= 0) {
          await FlameAudio.bgm.pause();
        } else if (_musicEnabled) {
          await FlameAudio.bgm.resume();
        }
      } else if (_bossBgmActive && _musicEnabled && _musicVolume > 0) {
        await ensureBgmPlaying();
      }
    } catch (_) {}
  }

  Future<void> setSfxVolume(double volume) async {
    _sfxVolume = volume.clamp(0.0, 1.0);
    if (_sfxVolume > 0 && !_sfxEnabled) {
      _sfxEnabled = true;
      await _savePrefBool(_sfxEnabledKey, true);
    }
    notifyListeners();
    await _savePrefDouble(_sfxVolumeKey, _sfxVolume);
  }

  void playUiClick() => _playSfx(GameConstants.sfxUiAudio);
  void playShoot() => playWeaponSfx(GameConstants.sfxShootAudio);
  void playWeaponSfx(String file) {
    // Giới hạn tần suất phát SFX bắn (>= 65ms) tránh nghẽn AudioTrack trên Android khi bắn liên thanh
    final now = DateTime.now().millisecondsSinceEpoch;
    if (now - _lastShootSfxMs < 65) {
      return;
    }
    _lastShootSfxMs = now;
    _playSfx(sfxFiles.contains(file) ? file : GameConstants.sfxShootAudio);
  }

  void playDash() => _playSfx(GameConstants.sfxDashAudio);
  void playLightning() => _playSfx(GameConstants.sfxLightningAudio);
  void playExplosion() => _playSfx(GameConstants.sfxExplosionAudio);
  void playSkill() => _playSfx(GameConstants.sfxSkillAudio);
  void playPlayerHurt() => _playSfx(GameConstants.sfxPlayerHurtAudio);
  void playVictory() => _playSfx(GameConstants.sfxVictoryAudio);
  void playGameOver() => _playSfx(GameConstants.sfxGameoverAudio);

  void playHit() {
    final now = DateTime.now().millisecondsSinceEpoch;
    if (now - _lastHitSfxMs < 75) return;
    _lastHitSfxMs = now;
    _playSfx(GameConstants.sfxHitAudio);
  }

  void playPickup() {
    final now = DateTime.now().millisecondsSinceEpoch;
    if (now - _lastPickupSfxMs < 55) return;
    _lastPickupSfxMs = now;
    _playSfx(GameConstants.sfxPickupAudio);
  }

  /// Âm thanh báo đạt mốc tiêu diệt để mở bảng chọn Buff
  void playBuffReady() => _playSfx(GameConstants.sfxBuffReadyAudio);

  void _playSfx(String file) {
    if (_disposed ||
        _isTestEnvironment ||
        _sfxSuspended ||
        _releasingSfx != null ||
        !_sfxEnabled ||
        _sfxVolume <= 0.0 ||
        !_startingSfx.add(file)) {
      return;
    }
    final generation = _sfxGeneration;
    late final Future<void> task;
    task = _startSfx(file, generation).whenComplete(() {
      _startingSfx.remove(file);
      _pendingSfx.remove(task);
    });
    _pendingSfx.add(task);
    unawaited(task);
  }

  Future<void> _startSfx(String file, int generation) async {
    try {
      await prepareSfx();
      if (_disposed ||
          _sfxSuspended ||
          !_sfxEnabled ||
          _sfxVolume <= 0 ||
          generation != _sfxGeneration) {
        return;
      }
      await _sfxPools[file]?.play(volume: _sfxVolume);
    } catch (error) {
      _failedSfx.add(file);
      final failedPool = _sfxPools.remove(file);
      try {
        await failedPool?.dispose();
      } catch (disposeError) {
        debugPrint('Cannot dispose failed SFX pool: $disposeError');
      }
      debugPrint('Cannot play SFX $file: $error');
    }
  }

  Future<void> _savePrefBool(String key, bool value) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(key, value);
    } catch (_) {}
  }

  Future<void> _savePrefDouble(String key, double value) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setDouble(key, value);
    } catch (_) {}
  }
}
