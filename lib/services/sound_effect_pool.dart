import 'dart:async';

import 'package:flame_audio/flame_audio.dart';
import 'package:flutter/foundation.dart';

/// Fixed-size SFX voices. Android SoundPool has no playback-complete events,
/// so each voice is explicitly stopped and returned after the asset duration.
abstract interface class SoundEffectPool {
  /// Reads PCM WAV metadata once during preload; no native duration polling.
  static Duration wavDuration(ByteData bytes) {
    if (bytes.lengthInBytes < 12 ||
        bytes.getUint32(0) != 0x52494646 ||
        bytes.getUint32(8) != 0x57415645) {
      throw const FormatException('Expected a RIFF/WAVE asset');
    }
    int? byteRate;
    int dataSize = 0;
    for (int offset = 12; offset + 8 <= bytes.lengthInBytes;) {
      final tag = bytes.getUint32(offset);
      final size = bytes.getUint32(offset + 4, Endian.little);
      final payload = offset + 8;
      if (size > bytes.lengthInBytes - payload) {
        throw const FormatException('Truncated WAV chunk');
      }
      if (tag == 0x666d7420 && size >= 16) {
        byteRate = bytes.getUint32(payload + 8, Endian.little);
      } else if (tag == 0x64617461) {
        dataSize += size;
      }
      offset = payload + size + (size & 1);
    }
    if (byteRate == null || byteRate <= 0 || dataSize <= 0) {
      throw const FormatException('WAV is missing audio metadata');
    }
    return Duration(
      microseconds: (dataSize * Duration.microsecondsPerSecond / byteRate)
          .ceil(),
    );
  }

  static Future<SoundEffectPool> create({
    required String file,
    required Duration duration,
    required int maxVoices,
    AudioPlayer Function()? playerFactory,
  }) async {
    if (maxVoices < 1 || duration <= Duration.zero) {
      throw ArgumentError('SFX needs a positive duration and voice count');
    }
    final voices = <_Voice>[];
    try {
      for (var i = 0; i < maxVoices; i++) {
        final player = (playerFactory ?? AudioPlayer.new)();
        // Also clean up a partially prepared player if preload fails.
        voices.add(_Voice(player));
        player.audioCache = FlameAudio.audioCache;
        player.positionUpdater = null; // SFX has no timeline/position UI.
        await player.setPlayerMode(
          defaultTargetPlatform == TargetPlatform.android
              ? PlayerMode.lowLatency
              : PlayerMode.mediaPlayer,
        );
        await player.setAudioContext(
          AudioContextConfig(focus: AudioContextConfigFocus.mixWithOthers)
              .build(),
        );
        await player.setReleaseMode(ReleaseMode.stop);
        await player.setSource(AssetSource(file));
      }
      return _FixedSoundEffectPool(
        voices,
        duration + const Duration(milliseconds: 30),
      );
    } catch (_) {
      for (final voice in voices) {
        try {
          await voice.player.dispose();
        } catch (_) {
          // Continue cleaning up the other players before propagating load failure.
        }
      }
      rethrow;
    }
  }

  Future<void> play({double volume = 1});
  Future<void> dispose();
}

class _Voice {
  final AudioPlayer player;
  bool busy = false;
  bool failed = false;
  Timer? timer;
  Future<void>? returning;
  _Voice(this.player);
}

class _FixedSoundEffectPool implements SoundEffectPool {
  final List<_Voice> _voices;
  final Duration _returnDelay;
  final Set<Future<void>> _pendingStarts = {};
  bool _disposed = false;
  Future<void>? _disposing;

  _FixedSoundEffectPool(this._voices, this._returnDelay);

  @override
  Future<void> play({double volume = 1}) {
    if (_disposed) return Future<void>.value();
    for (final voice in _voices) {
      if (voice.busy || voice.failed) continue;
      // Reserve before the first await; never grow on bursts.
      voice.busy = true;
      late final Future<void> task;
      task = _start(
        voice,
        volume,
      ).whenComplete(() => _pendingStarts.remove(task));
      _pendingStarts.add(task);
      return task;
    }
    // Drop excess SFX, never delay gameplay or queue it.
    return Future<void>.value();
  }

  Future<void> _start(_Voice voice, double volume) async {
    try {
      await voice.player.setVolume(volume);
      if (_disposed) return;
      await voice.player.resume();
      if (_disposed) return;
      voice.timer = Timer(_returnDelay, () {
        unawaited(_returnVoice(voice));
      });
    } catch (_) {
      voice.failed = true;
      voice.busy = false;
      rethrow;
    }
  }

  Future<void> _returnVoice(_Voice voice) =>
      voice.returning ??= _stopAndReturn(voice);

  Future<void> _stopAndReturn(_Voice voice) async {
    voice.timer?.cancel();
    voice.timer = null;
    try {
      await voice.player.stop();
    } catch (error) {
      // A failed voice stays unavailable until pool disposal.
      voice.failed = true;
      debugPrint('Cannot return SFX voice: $error');
    } finally {
      voice.busy = false;
      voice.returning = null;
    }
  }

  @override
  Future<void> dispose() => _disposing ??= _dispose();

  Future<void> _dispose() async {
    _disposed = true;
    for (final voice in _voices) {
      voice.timer?.cancel();
    }
    try {
      await Future.wait(_pendingStarts.toList());
    } catch (_) {
      // A failed start must not skip disposal of the other reserved voices.
    }
    await Future.wait([
      for (final voice in _voices)
        if (voice.returning != null) voice.returning!,
    ]);
    Object? firstError;
    for (final voice in _voices) {
      try {
        await voice.player.dispose();
      } catch (error) {
        firstError ??= error;
      }
    }
    if (firstError != null) throw firstError;
  }
}
