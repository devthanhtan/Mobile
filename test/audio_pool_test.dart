import 'dart:async';
import 'dart:io';

import 'package:flame_audio/flame_audio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:huit_deadline/constants.dart';
import 'package:huit_deadline/services/audio_settings_service.dart';
import 'package:huit_deadline/services/sound_effect_pool.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FakeAudioPool implements SoundEffectPool {
  int plays = 0;
  int disposals = 0;
  bool failStart = false;
  Completer<void>? startGate;
  final volumes = <double>[];

  @override
  Future<void> play({double volume = 1}) async {
    plays++;
    volumes.add(volume);
    await startGate?.future;
    if (failStart) throw StateError('Audio backend failed');
  }

  @override
  Future<void> dispose() async {
    disposals++;
  }
}

Future<void> flushAudio() async {
  for (var i = 0; i < 12; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

class FakeVoice extends Fake implements AudioPlayer {
  PlayerMode? observedMode;
  ReleaseMode? observedRelease;
  bool pollingDisabled = false;
  int loads = 0, resumes = 0, stops = 0, disposals = 0;
  int stopsAfterDisposal = 0;
  bool failLoad = false, failResume = false, failStop = false;
  Completer<void>? resumeGate;

  @override
  set audioCache(AudioCache value) {}
  @override
  set positionUpdater(dynamic value) {
    pollingDisabled = value == null;
  }

  @override
  Future<void> setPlayerMode(PlayerMode value) async {
    observedMode = value;
  }

  @override
  Future<void> setReleaseMode(ReleaseMode value) async {
    observedRelease = value;
  }

  @override
  Future<void> setAudioContext(AudioContext value) async {}
  @override
  Future<void> setSource(Source source) async {
    loads++;
    if (failLoad) throw StateError('load failed');
  }

  @override
  Future<void> setVolume(double value) async {}
  @override
  Future<void> resume() async {
    resumes++;
    await resumeGate?.future;
    if (failResume) throw StateError('resume failed');
  }

  @override
  Future<void> stop() async {
    if (disposals > 0) stopsAfterDisposal++;
    stops++;
    if (failStop) throw StateError('stop failed');
  }

  @override
  Future<void> dispose() async {
    disposals++;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  group('Audio settings', _audioSettingsTests);
  group('Sound effect voices', _soundEffectTests);
  group('WAV duration', _wavDurationTests);
}

void _audioSettingsTests() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test(
    'Exit waits for pending audio, releases pools and keeps saved preferences',
    () async {
      final pools = <FakeAudioPool>[];
      final service = AudioSettingsService.forTesting((_) async {
        final pool = FakeAudioPool();
        pools.add(pool);
        return pool;
      });
      await service.init();
      final gate = Completer<void>();
      pools[2].startGate = gate;
      service.playUiClick();
      await flushAudio();
      final exiting = service.suspendForExit();
      service.playDash();
      await flushAudio();
      expect(pools.every((pool) => pool.disposals == 0), isTrue);
      gate.complete();
      await exiting.timeout(const Duration(seconds: 5));
      expect(pools.every((pool) => pool.disposals == 1), isTrue);
      expect(pools[1].plays, 0);
      expect(service.musicEnabled, isTrue);
      expect(service.sfxEnabled, isTrue);
      service.playUiClick();
      await flushAudio();
      expect(pools.length, AudioSettingsService.sfxFiles.length);
      service.didChangeAppLifecycleState(AppLifecycleState.resumed);
      await service.prepareSfx();
      expect(pools.length, AudioSettingsService.sfxFiles.length * 2);
      await service.releaseSfx();
      service.dispose();
    },
  );

  test(
    'Concurrent preload and repeated SFX reuse the same prepared pools',
    () async {
      final pools = <String, FakeAudioPool>{};
      var creations = 0;
      final service = AudioSettingsService.forTesting((file) async {
        creations++;
        return pools[file] = FakeAudioPool();
      });
      await Future.wait([service.init(), service.init(), service.prepareSfx()]);
      expect(creations, AudioSettingsService.sfxFiles.length);
      for (var i = 0; i < 100; i++) {
        service.playUiClick();
        await flushAudio();
      }
      expect(creations, AudioSettingsService.sfxFiles.length);
      expect(pools[GameConstants.sfxUiAudio]!.plays, 100);
      await service.setSfxVolume(.4);
      service.playUiClick();
      await flushAudio();
      expect(pools[GameConstants.sfxUiAudio]!.volumes.last, .4);
      await service.setSfxEnabled(false);
      service.playUiClick();
      await flushAudio();
      expect(pools[GameConstants.sfxUiAudio]!.plays, 101);
      await service.releaseSfx();
      expect(pools.values.every((pool) => pool.disposals == 1), isTrue);
      service.dispose();
    },
  );

  test(
    'Notification shade keeps prepared sounds active without rebuilding pools',
    () async {
      final pools = <FakeAudioPool>[];
      final service = AudioSettingsService.forTesting((_) async {
        final pool = FakeAudioPool();
        pools.add(pool);
        return pool;
      });
      await service.init();
      service.didChangeAppLifecycleState(AppLifecycleState.inactive);
      service.playDash();
      await flushAudio();
      expect(pools.length, AudioSettingsService.sfxFiles.length);
      expect(pools[1].plays, 1);
      expect(pools.every((p) => p.disposals == 0), isTrue);
      service.didChangeAppLifecycleState(AppLifecycleState.resumed);
      await service.prepareSfx();
      expect(pools.length, AudioSettingsService.sfxFiles.length);
      await service.releaseSfx();
      service.dispose();
    },
  );

  test(
    'Backgrounding waits for pending starts and recreates pools on resume',
    () async {
      final pools = <FakeAudioPool>[];
      final service = AudioSettingsService.forTesting((_) async {
        final pool = FakeAudioPool();
        pools.add(pool);
        return pool;
      });
      await service.init();
      final gate = Completer<void>();
      pools[2].startGate = gate;
      service.playUiClick();
      await flushAudio();
      expect(pools[2].plays, 1);
      service.didChangeAppLifecycleState(AppLifecycleState.paused);
      service.playDash();
      await flushAudio();
      expect(pools.every((pool) => pool.disposals == 0), isTrue);
      gate.complete();
      await service.releaseSfx().timeout(const Duration(seconds: 5));
      expect(pools.every((pool) => pool.disposals == 1), isTrue);
      service.didChangeAppLifecycleState(AppLifecycleState.resumed);
      await service.prepareSfx();
      expect(pools.length, AudioSettingsService.sfxFiles.length * 2);
      service.playDash();
      await flushAudio();
      expect(pools[AudioSettingsService.sfxFiles.length + 1].plays, 1);
      await service.releaseSfx();
      service.dispose();
    },
  );

  test(
    'Release during preload cancels queued sounds without leaking pools',
    () async {
      final gate = Completer<SoundEffectPool>();
      final pools = <FakeAudioPool>[];
      var first = true;
      final service = AudioSettingsService.forTesting((_) async {
        final pool = FakeAudioPool();
        pools.add(pool);
        if (first) {
          first = false;
          return gate.future;
        }
        return pool;
      });
      final initialization = service.init();
      await flushAudio();
      service.playUiClick();
      final release = service.releaseSfx();
      gate.complete(pools.first);
      await Future.wait([initialization, release])
          .timeout(const Duration(seconds: 5));
      expect(pools.length, AudioSettingsService.sfxFiles.length);
      expect(
        pools.every((pool) => pool.disposals == 1 && pool.plays == 0),
        isTrue,
      );
      service.dispose();
    },
  );

  test(
    'Backend failures are handled and failed loads are not retried per shot',
    () async {
      var loadAttempts = 0;
      final uiPool = FakeAudioPool()..failStart = true;
      final service = AudioSettingsService.forTesting((file) async {
        if (file == GameConstants.sfxDashAudio) {
          loadAttempts++;
          throw StateError('Missing sound');
        }
        return file == GameConstants.sfxUiAudio ? uiPool : FakeAudioPool();
      });
      await service.init();
      for (var i = 0; i < 5; i++) {
        service.playDash();
        service.playUiClick();
        await flushAudio();
      }
      expect(loadAttempts, 1);
      expect(uiPool.plays, 1);
      await service.releaseSfx();
      expect(uiPool.disposals, 1);
      service.dispose();
    },
  );
}

void _soundEffectTests() {
  testWidgets(
    'SoundPool voices are preloaded, bounded, returned and reused without polling',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      final voices = <FakeVoice>[];
      final pool = await SoundEffectPool.create(
        file: 'sfx_shoot.wav',
        duration: const Duration(milliseconds: 100),
        maxVoices: 2,
        playerFactory: () {
          final v = FakeVoice();
          voices.add(v);
          return v;
        },
      );
      expect(voices.length, 2);
      expect(
        voices.every(
          (v) =>
              v.observedMode == PlayerMode.lowLatency &&
              v.observedRelease == ReleaseMode.stop &&
              v.pollingDisabled &&
              v.loads == 1,
        ),
        isTrue,
      );
      await Future.wait(List.generate(100, (_) => pool.play()));
      expect(voices.fold(0, (n, v) => n + v.resumes), 2);
      await tester.pump(const Duration(milliseconds: 120));
      expect(voices.every((v) => v.stops == 0), isTrue);
      await tester.pump(const Duration(milliseconds: 20));
      expect(voices.every((v) => v.stops == 1), isTrue);
      for (var i = 0; i < 30; i++) {
        await pool.play();
        await tester.pump(const Duration(milliseconds: 140));
      }
      expect(voices.length, 2);
      expect(voices.every((v) => v.loads == 1), isTrue);
      expect(voices.fold(0, (n, v) => n + v.resumes), 32);
      await pool.play();
      await pool.dispose();
      await pool.dispose();
      await tester.pump(const Duration(seconds: 1));
      expect(
        voices.every((v) => v.disposals == 1 && v.stopsAfterDisposal == 0),
        isTrue,
      );
    },
  );

  testWidgets('Disposal waits for native start and cancels delayed returns', (
    tester,
  ) async {
    final gate = Completer<void>();
    final voice = FakeVoice()..resumeGate = gate;
    final pool = await SoundEffectPool.create(
      file: 'sound.wav',
      duration: const Duration(milliseconds: 100),
      maxVoices: 1,
      playerFactory: () => voice,
    );
    final play = pool.play();
    await tester.pump();
    final disposal = pool.dispose();
    await tester.pump();
    expect(voice.disposals, 0);
    gate.complete();
    await Future.wait([play, disposal]);
    await tester.pump(const Duration(seconds: 1));
    await pool.play();
    expect(voice.resumes, 1);
    expect(voice.disposals, 1);
    expect(voice.stopsAfterDisposal, 0);
  });

  testWidgets('Partially preloaded pools dispose all players on failure', (
    tester,
  ) async {
    final voices = <FakeVoice>[];
    await expectLater(
      SoundEffectPool.create(
        file: 'missing.wav',
        duration: const Duration(milliseconds: 100),
        maxVoices: 3,
        playerFactory: () {
          final v = FakeVoice()..failLoad = voices.isNotEmpty;
          voices.add(v);
          return v;
        },
      ),
      throwsStateError,
    );
    expect(voices.length, 2);
    expect(voices.every((v) => v.disposals == 1), isTrue);
  });

  testWidgets('Failed native starts still allow complete disposal', (
    tester,
  ) async {
    final gate = Completer<void>();
    final voice = FakeVoice()
      ..resumeGate = gate
      ..failResume = true;
    final pool = await SoundEffectPool.create(
      file: 'sound.wav',
      duration: const Duration(milliseconds: 100),
      maxVoices: 1,
      playerFactory: () => voice,
    );
    final playCheck = expectLater(pool.play(), throwsStateError);
    await tester.pump();
    final disposal = pool.dispose();
    gate.complete();
    await playCheck;
    await disposal;
    expect(voice.disposals, 1);
  });

  testWidgets(
    'A failed return quarantines the voice instead of growing the pool',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      final voice = FakeVoice()..failStop = true;
      final pool = await SoundEffectPool.create(
        file: 'sound.wav',
        duration: const Duration(milliseconds: 10),
        maxVoices: 1,
        playerFactory: () => voice,
      );
      await pool.play();
      await tester.pump(const Duration(milliseconds: 50));
      for (var i = 0; i < 10; i++) {
        await pool.play();
      }
      expect(voice.resumes, 1);
      expect(voice.stops, 1);
      await pool.dispose();
    },
  );

  testWidgets('Non-Android platforms retain the supported media backend', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final voice = FakeVoice();
    final pool = await SoundEffectPool.create(
      file: 'sound.wav',
      duration: const Duration(milliseconds: 10),
      maxVoices: 1,
      playerFactory: () => voice,
    );
    expect(voice.observedMode, PlayerMode.mediaPlayer);
    expect(voice.pollingDisabled, isTrue);
    await pool.dispose();
  });
}

void _wavDurationTests() {
  test('Return deadlines follow the actual duration of every bundled SFX', () {
    for (final entry in {
      'sfx_shoot.wav': 90,
      'sfx_dash.wav': 180,
      'sfx_ui.wav': 60,
    }.entries) {
      final bytes = File('assets/audio/${entry.key}').readAsBytesSync();
      expect(
        SoundEffectPool.wavDuration(ByteData.sublistView(bytes)).inMicroseconds,
        closeTo(entry.value * 1000, 1000),
        reason: entry.key,
      );
    }
  });
  test('Extra chunks and odd-byte padding do not change audio duration', () {
    final source = File('assets/audio/sfx_shoot.wav').readAsBytesSync();
    final padded = Uint8List.fromList([
      ...source.take(12),
      0x4a,
      0x55,
      0x4e,
      0x4b,
      1,
      0,
      0,
      0,
      7,
      0,
      ...source.skip(12),
    ]);
    ByteData.sublistView(padded).setUint32(4, padded.length - 8, Endian.little);
    expect(
      SoundEffectPool.wavDuration(ByteData.sublistView(padded)),
      SoundEffectPool.wavDuration(ByteData.sublistView(source)),
    );
  });
  test('Invalid and truncated metadata is rejected before native players are created', () {
    expect(
      () => SoundEffectPool.wavDuration(ByteData(12)),
      throwsFormatException,
    );
    final source = File('assets/audio/sfx_shoot.wav').readAsBytesSync();
    expect(
      () => SoundEffectPool.wavDuration(
        ByteData.sublistView(source, 0, source.length - 10),
      ),
      throwsFormatException,
    );
    final badRate = Uint8List.fromList(source);
    ByteData.sublistView(badRate).setUint32(28, 0, Endian.little);
    expect(
      () => SoundEffectPool.wavDuration(ByteData.sublistView(badRate)),
      throwsFormatException,
    );
  });
}
