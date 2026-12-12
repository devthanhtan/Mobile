import 'dart:async';
import 'dart:math' as math;

import 'package:flame/components.dart';
import 'package:flutter/material.dart';

import '../constants.dart';
import '../game/huit_game.dart';

/// Balo lớn rớt ra khi Boss bị tiêu diệt.
/// Sinh viên tiến lại gần sẽ mở tung balo, rớt Điểm Rèn Luyện và nhiều Điểm Cộng.
class BossBackpackComponent extends PositionComponent
    with HasGameReference<HuitDeadlineGame> {
  Sprite? _closedSprite;
  Sprite? _openSprite;
  bool _opened = false;
  double _pulse = 0.0;
  static const double _openRadiusSq = 72.0 * 72.0;

  static final Paint _pixelPaint = Paint()..filterQuality = FilterQuality.none;
  static final Paint _glowPaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 3.0
    ..color = GameConstants.pixelGold;

  BossBackpackComponent({required super.position})
    : super(size: Vector2.all(72.0), anchor: Anchor.center, priority: 8);

  @override
  FutureOr<void> onLoad() async {
    await super.onLoad();
    try {
      final sheet = await game.images.load('item/item_backpack_sheet.png');
      final cell = sheet.height.toDouble();
      _closedSprite = Sprite(
        sheet,
        srcPosition: Vector2.zero(),
        srcSize: Vector2(cell, cell),
      );
      _openSprite = Sprite(
        sheet,
        srcPosition: Vector2(cell, 0),
        srcSize: Vector2(cell, cell),
      );
    } catch (_) {
      final base = await game.images.load(GameConstants.itemBackpackPath);
      _closedSprite = Sprite(base);
      _openSprite = _closedSprite;
    }
  }

  @override
  void update(double dt) {
    super.update(dt);
    _pulse += dt * 4.5;
    if (_opened || game.isGameOver || game.isVictory) return;

    final player = game.player;
    if (player == null || !player.isMounted) return;
    final dx = player.position.x - position.x;
    final dy = player.position.y - position.y;
    if (dx * dx + dy * dy <= _openRadiusSq) {
      _opened = true;
      game.onBossBackpackOpened(position);
    }
  }

  @override
  void render(Canvas canvas) {
    final center = Offset(size.x * 0.5, size.y * 0.5);
    if (!_opened) {
      final radius = 34.0 + math.sin(_pulse) * 4.0;
      _glowPaint.color = GameConstants.pixelGold.withValues(
        alpha: 0.45 + 0.35 * ((math.sin(_pulse) + 1) * 0.5),
      );
      canvas.drawCircle(center, radius, _glowPaint);
    }
    final sprite = _opened ? _openSprite : _closedSprite;
    sprite?.render(canvas, size: size, overridePaint: _pixelPaint);
  }
}

/// Cổng dịch chuyển xuất hiện từ từ ở giữa bản đồ sau khi mở Balo Boss để quay về Sảnh chờ.
class ReturnPortalComponent extends PositionComponent
    with HasGameReference<HuitDeadlineGame> {
  SpriteAnimationComponent? _portalAnim;
  double _blinkTime = 0.0;
  double _spawnProgress = 0.0;
  static const double _spawnDuration = 1.15;
  bool _triggered = false;
  bool _readyToEnter = false;
  static const double _enterRadiusSq = 58.0 * 58.0;
  static const double _leaveRadiusSq = 96.0 * 96.0;

  static final Paint _ringPaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 3.0
    ..color = GameConstants.pixelCyan;
  static final Paint _glowFillPaint = Paint();

  ReturnPortalComponent({required super.position})
    : super(size: Vector2.all(88.0), anchor: Anchor.center, priority: 8) {
    scale.setAll(0.05);
  }

  @override
  FutureOr<void> onLoad() async {
    await super.onLoad();
    try {
      final sheet = await game.images.load(GameConstants.portalGateSheetPath);
      final cell = sheet.height.toDouble();
      final cols = (sheet.width ~/ cell.round()).clamp(1, 16);
      final sprites = List<Sprite>.generate(
        cols,
        (i) => Sprite(
          sheet,
          srcPosition: Vector2(i * cell, 0),
          srcSize: Vector2(cell, cell),
        ),
      );
      _portalAnim = SpriteAnimationComponent(
        animation: SpriteAnimation.spriteList(
          sprites,
          stepTime: 0.14,
          loop: true,
        ),
        size: size,
        anchor: Anchor.center,
        position: Vector2(size.x * 0.5, size.y * 0.5),
        paint: Paint()..filterQuality = FilterQuality.none,
      )..opacity = 0.0;
      add(_portalAnim!);
    } catch (_) {}
  }

  @override
  void update(double dt) {
    super.update(dt);
    _blinkTime += dt * 6.0;

    // Hiệu ứng cổng mở rộng và hiện dần từ từ (ease-out cubic)
    if (_spawnProgress < 1.0) {
      _spawnProgress = (_spawnProgress + dt / _spawnDuration).clamp(0.0, 1.0);
      final eased = 1.0 - math.pow(1.0 - _spawnProgress, 3).toDouble();
      scale.setAll(0.05 + 0.95 * eased);
      _portalAnim?.opacity = eased;
      return;
    }

    if (_triggered || game.isGameOver || game.isVictory) return;

    final player = game.player;
    if (player == null || !player.isMounted) return;
    final dx = player.position.x - position.x;
    final dy = player.position.y - position.y;
    final distanceSq = dx * dx + dy * dy;
    // Rời vùng cổng trước để không tự về sảnh nếu người chơi đang đứng sẵn ở giữa map.
    if (!_readyToEnter) {
      _readyToEnter = distanceSq > _leaveRadiusSq;
      return;
    }
    if (distanceSq <= _enterRadiusSq) {
      _triggered = true;
      game.completeStageThroughPortal();
    }
  }

  @override
  void render(Canvas canvas) {
    final center = Offset(size.x * 0.5, size.y * 0.5);
    final appear = _spawnProgress.clamp(0.0, 1.0);
    _glowFillPaint.color = GameConstants.pixelCyan.withValues(
      alpha: 0.18 * appear,
    );
    canvas.drawCircle(center, 42.0, _glowFillPaint);

    final alpha = (0.35 + 0.55 * ((math.sin(_blinkTime) + 1) * 0.5)) * appear;
    _ringPaint.color =
        ((_blinkTime.floor() % 2 == 0)
                ? GameConstants.pixelCyan
                : GameConstants.pixelGold)
            .withValues(alpha: alpha);
    canvas.drawCircle(
      center,
      44.0 + math.sin(_blinkTime) * 4.0,
      _ringPaint,
    );
  }
}
