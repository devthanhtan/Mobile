import 'dart:async';
import 'dart:math' as math;

import 'package:flame/collisions.dart';
import 'package:flame/components.dart';
import 'package:flutter/material.dart';

import '../constants.dart';
import '../models/run_features.dart';
import '../game/huit_game.dart';
import '../services/audio_settings_service.dart';
import '../utils/pixel_sprite_cache.dart';

enum _EnemyAnimState { move, hit, death }

/// Quái thường sử dụng SpriteAnimationComponent với bộ hoạt ảnh đã cache sẵn 1 lần:
/// - Deadline: chuông báo thức rung lắc đuổi theo.
/// - Email: phong bì vẫy cánh + huy hiệu đỏ bắn tầm xa.
/// - Quiz: tờ đề tím lao nhanh + dấu ! nhấp nháy bắn chùm.
/// Mỗi con có: move 4 frame, hit 1 frame (nháy trắng), death 4 frame.
class EnemyComponent extends PositionComponent
    with CollisionCallbacks, HasGameReference<HuitDeadlineGame> {
  static int _nextEnemyId = 0;

  final int _enemyId = _nextEnemyId++;
  final NormalEnemyType type;
  final bool isElite;
  final double difficultyScale;
  Map<String, dynamic>? _savedState;
  bool get isFlying => type == NormalEnemyType.email;
  double _flightTime = 0;
  final double maxHp;
  double hp;
  final double speed;
  double _slowTimer = 0;
  double get movementSpeed =>
      speed * (_slowTimer > 0 ? 0.65 : 1) * game.session.enemySpeedScale;
  void slowFor(double seconds) => _slowTimer = math.max(_slowTimer, seconds);
  final double contactDamage;
  final int scoreValue;

  SpriteAnimationComponent? _animComponent;
  ActorAnimationBundle? _anims;
  _EnemyAnimState _animState = _EnemyAnimState.move;
  CircleHitbox? _hitbox;

  double _hitFlashTimer = 0;
  double _deathAnimTimer = 0;
  static const double _deathAnimDuration = 0.24;
  double _rangedTimer = 2.6;
  // Quái Quiz có kỹ năng Lướt tạo bất ngờ (telegraph -> dash)
  double _dashCooldown = 3.2;
  double _dashWindupTimer = 0.0;
  double _dashActiveTimer = 0.0;
  double _dashDirX = 0.0;
  double _dashDirY = 0.0;
  bool isDead = false;
  bool isVanishing = false;
  double _vanishTimer = 0;
  static const double _vanishDuration = 0.45;

  // Bộ đệm AI giảm tải cho quái ở xa
  int _aiFrameCounter = 0;
  double _cachedDirX = 0;
  double _cachedDirY = 0;

  // Toàn bộ Paint static cache
  static final Paint _spritePaintTemplate = Paint()
    ..filterQuality = FilterQuality.none;
  static final Paint _hpBgPaint = Paint()
    ..color = GameConstants.pixelInk.withValues(alpha: 0.78);
  static final Paint _hpFillPaint = Paint()
    ..color = GameConstants.hudDangerColor;
  static final Paint _eliteHpFillPaint = Paint()
    ..color = GameConstants.pixelGold;
  static final Paint _eliteAuraPaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 2.6
    ..color = GameConstants.pixelGold.withValues(alpha: 0.85);
  final Paint _vanishRingPaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 2.5
    ..color = GameConstants.pixelCyan;

  final Vector2 _shadowPos = Vector2.zero();
  final Vector2 _shadowSize = Vector2.zero();

  EnemyComponent({
    required super.position,
    required this.type,
    this.difficultyScale = 1.0,
    this.isElite = false,
  }) : maxHp = _baseHp(type) * difficultyScale * (isElite ? 1.9 : 1.0),
       hp = _baseHp(type) * difficultyScale * (isElite ? 1.9 : 1.0),
       speed =
           _baseSpeed(type) *
           (1.0 + (difficultyScale - 1.0) * 0.25) *
           (isElite ? 1.12 : 1.0),
       contactDamage = _baseDamage(type) * (isElite ? 1.25 : 1.0),
       scoreValue = _baseScore(type) * (isElite ? 3 : 1),
       super(
         size: Vector2.all(
           (type == NormalEnemyType.quiz
                   ? GameConstants.enemySize + 8
                   : GameConstants.enemySize) *
               (isElite ? 1.32 : 1.0),
         ),
         anchor: Anchor.center,
         priority: isElite ? 10 : 9,
       ) {
    _aiFrameCounter = _enemyId % GameConstants.farEnemyAiFrameInterval;
    // Bóng đổ dưới chân tỉ lệ theo kích thước quái (~68% chiều ngang, ~22% chiều cao)
    _shadowSize.setValues(size.x * 0.68, size.y * 0.22);
    _shadowPos.setValues(
      (size.x - _shadowSize.x) * 0.5,
      size.y - _shadowSize.y * 0.85 + (isFlying ? size.y * 0.30 : 0),
    );
  }

  Map<String, dynamic> checkpoint() => {
    'type': type.name,
    'elite': isElite,
    'difficulty': difficultyScale,
    'hp': hp,
    'x': x,
    'y': y,
    'slow': _slowTimer,
    'ranged': _rangedTimer,
    'dashCd': _dashCooldown,
    'windup': _dashWindupTimer,
    'dashTime': _dashActiveTimer,
    'dashX': _dashDirX,
    'dashY': _dashDirY,
    'dirX': _cachedDirX,
    'dirY': _cachedDirY,
    'flight': _flightTime,
  };
  factory EnemyComponent.fromCheckpoint(Map<String, dynamic> data) =>
      EnemyComponent(
        position: Vector2(data.number('x', 640), data.number('y', 640)),
        type: NormalEnemyType.values.firstWhere(
          (v) => v.name == data['type'],
          orElse: () => NormalEnemyType.deadline,
        ),
        difficultyScale: data.number('difficulty', 1).clamp(1, 100),
        isElite: data['elite'] == true,
      ).._savedState = data;
  void _restoreCheckpoint() {
    final d = _savedState;
    if (d == null) return;
    hp = d.number('hp', maxHp).clamp(.01, maxHp);
    _slowTimer = d.number('slow');
    _rangedTimer = d.number('ranged', 2.6);
    _dashCooldown = d.number('dashCd', 3.2);
    _dashWindupTimer = d.number('windup');
    _dashActiveTimer = d.number('dashTime');
    _dashDirX = d.number('dashX');
    _dashDirY = d.number('dashY');
    _cachedDirX = d.number('dirX');
    _cachedDirY = d.number('dirY');
    _flightTime = d.number('flight');
    _savedState = null;
    _updateFlightPose(0);
  }

  static double _baseHp(NormalEnemyType type) {
    switch (type) {
      case NormalEnemyType.deadline:
        return 36.0;
      case NormalEnemyType.email:
        return 24.0;
      case NormalEnemyType.quiz:
        return 65.0;
    }
  }

  static double _baseSpeed(NormalEnemyType type) {
    switch (type) {
      case NormalEnemyType.deadline:
        return 96.0;
      case NormalEnemyType.email:
        return 128.0;
      case NormalEnemyType.quiz:
        return 76.0;
    }
  }

  static double _baseDamage(NormalEnemyType type) {
    switch (type) {
      case NormalEnemyType.deadline:
        return 9.0;
      case NormalEnemyType.email:
        return 8.0;
      case NormalEnemyType.quiz:
        return 13.0;
    }
  }

  static int _baseScore(NormalEnemyType type) {
    switch (type) {
      case NormalEnemyType.deadline:
        return 20;
      case NormalEnemyType.email:
        return 25;
      case NormalEnemyType.quiz:
        return 35;
    }
  }

  @override
  FutureOr<void> onLoad() async {
    await super.onLoad();

    // Lấy trực tiếp bộ SpriteAnimation đã cache 1 lần trong PixelSpriteCache (không tạo lại khi spawn)
    _anims = game.spriteCache.enemyAnimations[type];
    if (_anims == null) {
      await game.spriteCache.buildAllEnemyAnimations(game.images);
      _anims = game.spriteCache.enemyAnimations[type];
    }

    _animComponent = SpriteAnimationComponent(
      animation: _anims?.walk,
      size: size,
      anchor: Anchor.center,
      position: Vector2(size.x * 0.5, size.y * 0.5),
      paint: Paint()..filterQuality = FilterQuality.none,
    );
    add(_animComponent!);
    _flightTime = _enemyId * 1.7; // Không để cả đàn nhún cùng nhịp.
    _updateFlightPose(0);

    _hitbox = CircleHitbox(
      radius: (size.x * GameConstants.hitboxRatio) * 0.5,
      anchor: Anchor.center,
      position: Vector2(size.x * 0.5, size.y * 0.5),
    )..collisionType = CollisionType.passive;
    add(_hitbox!);
  }

  void _setAnimState(_EnemyAnimState next) {
    if (_animState == next || _animComponent == null || _anims == null) {
      return;
    }
    _animState = next;
    switch (next) {
      case _EnemyAnimState.move:
        _animComponent!.animation = _anims!.walk;
        break;
      case _EnemyAnimState.hit:
        _animComponent!.animation = _anims!.hit;
        break;
      case _EnemyAnimState.death:
        _animComponent!.animation = _anims!.death;
        break;
    }
  }

  @override
  void onMount() {
    super.onMount();
    game.registerEnemy(this);
    _restoreCheckpoint();
  }

  @override
  void onRemove() {
    game.unregisterEnemy(this);
    super.onRemove();
  }

  /// Hiệu ứng biến mất khi hết 5 phút và Boss chuẩn bị xuất hiện
  void vanishAndDisappear() {
    if (isDead || isVanishing) {
      return;
    }
    isVanishing = true;
    _vanishTimer = 0;
  }

  void takeDamage(
    double amount,
    Vector2 knockbackDir, {
    double knockbackDistance = 7.0,
  }) {
    if (isDead || isVanishing) {
      return;
    }
    hp -= amount;
    _hitFlashTimer = 0.09;
    AudioSettingsService.instance.playHit();
    _setAnimState(_EnemyAnimState.hit);

    final kbLenSq = knockbackDir.length2;
    if (kbLenSq > 0.0001 && knockbackDistance > 0) {
      final invLen = knockbackDistance / math.sqrt(kbLenSq);
      final minBound = GameConstants.arenaPlayableMargin + size.x * 0.5;
      final maxBoundX =
          GameConstants.arenaWidth -
          GameConstants.arenaPlayableMargin -
          size.x * 0.5;
      final maxBoundY =
          GameConstants.arenaHeight -
          GameConstants.arenaPlayableMargin -
          size.y * 0.5;
      position.x = (position.x + knockbackDir.x * invLen).clamp(
        minBound,
        maxBoundX,
      );
      position.y = (position.y + knockbackDir.y * invLen).clamp(
        minBound,
        maxBoundY,
      );
    }

    game.spawnHitParticles(
      x: position.x,
      y: position.y,
      color: GameConstants.pixelWhite,
      count: 3,
      speed: 95.0,
      size: 3.5,
    );
    game.spawnDamageNumber(
      x: position.x,
      y: position.y,
      amount: amount.round(),
      color: GameConstants.pixelGold,
    );

    if (hp <= 0) {
      isDead = true;
      _deathAnimTimer = _deathAnimDuration;
      _hitbox?.collisionType = CollisionType.inactive;
      game.unregisterEnemy(this);
      _setAnimState(_EnemyAnimState.death);
      game.spawnHitParticles(
        x: position.x,
        y: position.y,
        color: GameConstants.hudDangerColor,
        count: 6,
        speed: 130.0,
        size: 4.5,
      );
      game.onEnemyKilledAt(
        position.x,
        position.y,
        scoreValue,
        isElite: isElite,
      );
    }
  }

  @override
  void render(Canvas canvas) {
    if (isVanishing) {
      final t = (_vanishTimer / _vanishDuration).clamp(0.0, 1.0);
      _vanishRingPaint.color = GameConstants.pixelCyan.withValues(
        alpha: 1.0 - t,
      );
      canvas.drawCircle(
        Offset(size.x * 0.5, size.y * 0.5),
        (size.x * 0.55) * (1.0 + t * 0.7),
        _vanishRingPaint,
      );
      return;
    }

    final shadow = game.sharedShadowSprite;
    if (shadow != null && !isDead) {
      shadow.render(
        canvas,
        position: _shadowPos,
        size: _shadowSize,
        overridePaint: _spritePaintTemplate,
      );
      if (isElite) {
        canvas.drawOval(
          Rect.fromLTWH(
            _shadowPos.x - 4,
            _shadowPos.y - 3,
            _shadowSize.x + 8,
            _shadowSize.y + 6,
          ),
          _eliteAuraPaint,
        );
      }
    }

    // Vẽ trong hệ tọa độ của quái để thanh máu đi theo đúng thân.
    if (!isVanishing && !isDead && (hp < maxHp || isElite)) {
      final ratio = (hp / maxHp).clamp(0.0, 1.0);
      final barW = size.x * 0.78;
      final left = (size.x - barW) * 0.5;
      final top =
          -7 + (_animComponent?.position.y ?? size.y * 0.5) - size.y * 0.5;
      canvas.drawRect(Rect.fromLTWH(left, top, barW, 4), _hpBgPaint);
      canvas.drawRect(
        Rect.fromLTWH(left, top, barW * ratio, 4),
        isElite ? _eliteHpFillPaint : _hpFillPaint,
      );
    }
  }

  @override
  void renderTree(Canvas canvas) {
    final half = size.x * (isFlying ? 1.1 : 0.7);
    if (!game.isVisibleInCamera(position.x, position.y, half, half)) {
      return;
    }

    super.renderTree(canvas);
  }

  void _updateFlightPose(double dt) {
    if (!isFlying) return;
    _flightTime += dt;
    final wave = math.sin(_flightTime * 5);
    // Thân là tâm ngắm/va chạm; bóng chiếu xuống nền để thể hiện độ cao.
    // Thân chỉ nhún tối đa 3 px, không đổi đường đi hay tốc độ AI.
    _animComponent?.position.y = size.y * 0.5 + wave * 3;
    _animComponent?.angle = math.sin(_flightTime * 2.5) * 0.045;
    _shadowSize.x = size.x * (0.60 + wave * 0.025);
    _shadowPos.x = (size.x - _shadowSize.x) * 0.5;
  }

  @override
  void update(double dt) {
    final oldX = position.x, oldY = position.y;
    super.update(dt);
    if (game.isGameOver || game.isVictory) {
      return;
    }
    _slowTimer = math.max(0, _slowTimer - dt);

    // Chạy nốt hoạt ảnh death 4 frame rồi xóa khỏi world
    if (isDead) {
      _deathAnimTimer -= dt;
      if (_deathAnimTimer <= 0) {
        removeFromParent();
      }
      return;
    }

    if (isVanishing) {
      _vanishTimer += dt;
      final t = (_vanishTimer / _vanishDuration).clamp(0.0, 1.0);
      final s = math.max(0.05, 1.0 - t);
      scale.setValues(s, s);
      angle += dt * 10.0;
      if (_animComponent != null) {
        _animComponent!.opacity = (1.0 - t).clamp(0.0, 1.0);
      }
      if (_vanishTimer >= _vanishDuration) {
        removeFromParent();
      }
      return;
    }

    _updateFlightPose(dt);

    if (_hitFlashTimer > 0) {
      _hitFlashTimer -= dt;
      if (_hitFlashTimer <= 0) {
        _setAnimState(_EnemyAnimState.move);
      }
    }

    final player = game.player;
    if (player == null || !player.isMounted) {
      return;
    }

    final dx = player.position.x - position.x;
    final dy = player.position.y - position.y;
    final distSq = dx * dx + dy * dy;

    // Quái ở xa người chơi: chỉ tính lại hướng AI mỗi 3 frame
    final isFar = distSq > GameConstants.farEnemyAiDistanceSq;
    _aiFrameCounter++;
    final shouldRefreshAi =
        !isFar ||
        (_aiFrameCounter % GameConstants.farEnemyAiFrameInterval == 0);

    if (shouldRefreshAi && distSq > 196.0) {
      final invDist = 1.0 / math.sqrt(distSq);
      _cachedDirX = dx * invDist;
      _cachedDirY = dy * invDist;

      // Hướng trái = lật ngang (scale.x = -1.0)
      if (_animComponent != null && _cachedDirX.abs() > 0.05) {
        final desiredScaleX = _cachedDirX < 0 ? -1.0 : 1.0;
        if (_animComponent!.scale.x != desiredScaleX) {
          _animComponent!.scale.x = desiredScaleX;
        }
      }
    }

    if (distSq > 196.0) {
      if (type == NormalEnemyType.quiz && _dashWindupTimer > 0) {
        // Đang nạp lực chuẩn bị lướt: đứng khựng lại cảnh báo
        _dashWindupTimer -= dt;
        if (_dashWindupTimer <= 0) {
          _dashActiveTimer = 0.28;
        }
      } else if (type == NormalEnemyType.quiz && _dashActiveTimer > 0) {
        // Lướt tốc độ cao tạo bất ngờ
        _dashActiveTimer -= dt;
        final dashStep = movementSpeed * 3.1 * dt;
        position.x += _dashDirX * dashStep;
        position.y += _dashDirY * dashStep;
      } else {
        final step = movementSpeed * dt;
        position.x += _cachedDirX * step;
        position.y += _cachedDirY * step;
      }
    }

    if (type == NormalEnemyType.email) {
      _rangedTimer -= dt;
      if (_rangedTimer <= 0 && distSq < 480.0 * 480.0) {
        _rangedTimer = 2.4 * game.session.rangedIntervalScale;
        game.spawnBullet(
          x: position.x,
          y: position.y,
          dirX: dx,
          dirY: dy,
          damage: 8.0,
          speed: GameConstants.enemyBulletSpeed,
          color: GameConstants.hudDangerColor,
          maxDistance: 500.0,
          isEnemyBullet: true,
          bulletRadius: 7.0,
        );
      }
    } else if (type == NormalEnemyType.quiz) {
      _dashCooldown -= dt;
      if (_dashCooldown <= 0 &&
          _dashWindupTimer <= 0 &&
          _dashActiveTimer <= 0 &&
          distSq < 360.0 * 360.0 &&
          distSq > 80.0 * 80.0) {
        _dashCooldown = 4.2;
        _dashWindupTimer = 0.35;
        final invDist = 1.0 / math.sqrt(distSq);
        _dashDirX = dx * invDist;
        _dashDirY = dy * invDist;
        game.spawnHitParticles(
          x: position.x,
          y: position.y,
          color: GameConstants.pixelViolet,
          count: 5,
          speed: 75.0,
          size: 4.0,
        );
      }
    }
    if (!isFlying) game.arena.resolve(this, oldX, oldY, size.x * .3);
  }
}

/// Phân loại quái thường trong giai đoạn sinh tồn 5 phút
enum NormalEnemyType {
  deadline, // Đồng hồ báo thức rung chuông đuổi theo
  email, // Phong bì vẫy cánh + huy hiệu đỏ bắn xa
  quiz, // Đề thi tím lao nhanh + dấu ! nhấp nháy
}
