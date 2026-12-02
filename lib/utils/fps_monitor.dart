import 'dart:ui' show FramePhase;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import '../constants.dart';
import '../game/huit_game.dart';

/// Ảnh chụp số liệu hiệu năng cập nhật chậm (2 Hz) để không làm nặng UI
class FpsSnapshot {
  final double fps;
  final double frameTimeMs;
  final double buildTimeMs;
  final double rasterTimeMs;
  final double gameUpdateMs;
  final int enemyCount;
  final int bulletCount;
  final int particleCount;
  final double p95FrameMs;
  final double maxFrameMs;
  final int lateFrames;
  final int sampledFrames;

  const FpsSnapshot({
    this.fps = 60.0,
    this.frameTimeMs = 16.6,
    this.buildTimeMs = 0.0,
    this.rasterTimeMs = 0.0,
    this.gameUpdateMs = 0.0,
    this.enemyCount = 0,
    this.bulletCount = 0,
    this.particleCount = 0,
    this.p95FrameMs = 0,
    this.maxFrameMs = 0,
    this.lateFrames = 0,
    this.sampledFrames = 0,
  });
}

/// Đo nhịp giữa các frame thực, độc lập với tổng độ trễ build + raster.
class FrameTimingWindow {
  static const int capacity = 120;
  final _intervals = List<double>.filled(capacity, 0);
  final _builds = List<double>.filled(capacity, 0);
  final _rasters = List<double>.filled(capacity, 0);
  final _late = List<bool>.filled(capacity, false);
  int? _lastVsyncUs;
  int _cursor = 0;
  int _count = 0;

  void reset() {
    _lastVsyncUs = null;
    _cursor = _count = 0;
  }

  void add(FrameTiming timing, {double frameBudgetMs = 1000 / 60}) {
    final vsyncUs = timing.timestampInMicroseconds(FramePhase.vsyncStart);
    final previous = _lastVsyncUs;
    if (previous != null && vsyncUs <= previous) return;
    _lastVsyncUs = vsyncUs;
    if (previous == null) return;
    final intervalMs = (vsyncUs - previous) / 1000;
    final buildMs = timing.buildDuration.inMicroseconds / 1000;
    final rasterMs = timing.rasterDuration.inMicroseconds / 1000;
    _intervals[_cursor] = intervalMs;
    _builds[_cursor] = buildMs;
    _rasters[_cursor] = rasterMs;
    _late[_cursor] =
        intervalMs > frameBudgetMs * 1.5 ||
        buildMs > frameBudgetMs ||
        rasterMs > frameBudgetMs;
    _cursor = (_cursor + 1) % capacity;
    if (_count < capacity) _count++;
  }

  FpsSnapshot snapshot({
    double gameUpdateMs = 0,
    int enemyCount = 0,
    int bulletCount = 0,
    int particleCount = 0,
  }) {
    double totalInterval = 0, totalBuild = 0, totalRaster = 0;
    int lateFrames = 0;
    for (var i = 0; i < _count; i++) {
      totalInterval += _intervals[i];
      totalBuild += _builds[i];
      totalRaster += _rasters[i];
      if (_late[i]) lateFrames++;
    }
    final sorted = _intervals.take(_count).toList()..sort();
    return FpsSnapshot(
      fps: totalInterval > 0 ? 1000 * _count / totalInterval : 0,
      frameTimeMs: _count > 0 ? totalInterval / _count : 0,
      buildTimeMs: _count > 0 ? totalBuild / _count : 0,
      rasterTimeMs: _count > 0 ? totalRaster / _count : 0,
      gameUpdateMs: gameUpdateMs,
      enemyCount: enemyCount,
      bulletCount: bulletCount,
      particleCount: particleCount,
      p95FrameMs: sorted.isEmpty ? 0 : sorted[(_count * .95).ceil() - 1],
      maxFrameMs: sorted.isEmpty ? 0 : sorted.last,
      lateFrames: lateFrames,
      sampledFrames: _count,
    );
  }
}

/// Overlay đo FPS & frame time — CHỈ hoạt động khi kDebugMode, kProfileMode
/// hoặc truyền cờ --dart-define=SHOW_FPS=true (tắt hoàn toàn ở bản release).
class FpsOverlayWidget extends StatefulWidget {
  final HuitDeadlineGame game;

  const FpsOverlayWidget({super.key, required this.game});

  static bool get isEnabled =>
      kDebugMode || kProfileMode || GameConstants.showFpsOverlayEnv;

  @override
  State<FpsOverlayWidget> createState() => _FpsOverlayWidgetState();
}

class _FpsOverlayWidgetState extends State<FpsOverlayWidget>
    with WidgetsBindingObserver {
  final ValueNotifier<FpsSnapshot> _snapshotNotifier = ValueNotifier(
    const FpsSnapshot(),
  );

  final _window = FrameTimingWindow();
  int _lastPublishMs = 0;

  @override
  void initState() {
    super.initState();
    if (FpsOverlayWidget.isEnabled) {
      SchedulerBinding.instance.addTimingsCallback(_onFrameTimings);
      WidgetsBinding.instance.addObserver(this);
    }
  }

  void _onFrameTimings(List<FrameTiming> timings) {
    if (!mounted || timings.isEmpty) {
      return;
    }
    if (widget.game.paused) {
      _window.reset();
      return;
    }
    final refreshRate = View.of(context).display.refreshRate;
    final budgetMs = 1000 / (refreshRate > 0 ? refreshRate : 60);
    for (final timing in timings) {
      _window.add(timing, frameBudgetMs: budgetMs);
    }

    // Chỉ cập nhật UI mỗi 500ms (2 Hz) để không gây rebuild 60 lần/giây
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    if (nowMs - _lastPublishMs < 500) {
      return;
    }
    _lastPublishMs = nowMs;

    _snapshotNotifier.value = _window.snapshot(
      gameUpdateMs: widget.game.lastAvgUpdateMs,
      enemyCount: widget.game.enemies.length,
      bulletCount: widget.game.activeBullets.length,
      particleCount: widget.game.activeParticleCount,
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _window.reset();
    _lastPublishMs = 0;
  }

  @override
  void dispose() {
    if (FpsOverlayWidget.isEnabled) {
      SchedulerBinding.instance.removeTimingsCallback(_onFrameTimings);
      WidgetsBinding.instance.removeObserver(this);
    }
    _snapshotNotifier.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!FpsOverlayWidget.isEnabled) {
      return const SizedBox.shrink();
    }

    return RepaintBoundary(
      child: IgnorePointer(
        child: ValueListenableBuilder<FpsSnapshot>(
          valueListenable: _snapshotNotifier,
          builder: (context, s, _) {
            final fpsColor = s.fps >= 55.0
                ? GameConstants.hudHpHealthyColor
                : (s.fps >= 40.0
                      ? GameConstants.hudGoldColor
                      : GameConstants.hudDangerColor);
            return Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: GameConstants.hudPixelBoxDecoration(
                color: GameConstants.hudSurfaceColor,
                borderColor: GameConstants.cardBorderColor,
                borderWidth: 1.5,
                withShadow: false,
              ),
              child: Text(
                'FPS ${s.fps.toStringAsFixed(0)} | '
                '${s.frameTimeMs.toStringAsFixed(1)}ms '
                'p95:${s.p95FrameMs.toStringAsFixed(1)} '
                'max:${s.maxFrameMs.toStringAsFixed(1)} '
                'late:${s.lateFrames}/${s.sampledFrames}\n'
                '(U:${s.buildTimeMs.toStringAsFixed(1)} '
                'R:${s.rasterTimeMs.toStringAsFixed(1)} '
                'G:${s.gameUpdateMs.toStringAsFixed(1)}) | '
                'E:${s.enemyCount} B:${s.bulletCount} P:${s.particleCount}',
                style: GameConstants.hudTextStyle(
                  fontSize: 9.5,
                  color: fpsColor,
                  fontWeight: FontWeight.w800,
                  tabularNumbers: true,
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
