import 'dart:async';
import 'dart:math' as math;

import 'package:flame/collisions.dart';
import 'package:flame/components.dart';
import 'package:flutter/material.dart';

import '../constants.dart';
import '../game/huit_game.dart';
import '../models/stage_info.dart';
import '../models/run_features.dart';
import '../utils/pixel_sprite_cache.dart';
import 'combat_field_layer.dart';

class _Conduit {
  double x = 0, y = 0, hp = 0, maxHp = 70;
}

enum _BossState { intro, chase, radialTelegraph, chargeTelegraph, charging }

enum _BossAnimKey { idle, attack, phase2, hit, death }

/// Boss Thi Cuối Kỳ sử dụng SpriteAnimationComponent với bộ hoạt ảnh đã cache sẵn 1 lần:
/// - idle: 4 frame
/// - attack: 4 frame (báo trước tụ lực rồi tung chiêu)
/// - phase 2: 4 frame (nổi giận, sừng đỏ sáng)
/// - death: 6 frame
/// - hit: 1 frame (nháy trắng)
class BossComponent extends PositionComponent
    with CollisionCallbacks, HasGameReference<HuitDeadlineGame> {
  final StageInfo stage;
  final double maxHp;
  final double strength;
  final Map<String, dynamic>? savedState;
  double hp;

  SpriteAnimationComponent? _animComponent;
  BossAnimationBundle? _anims;
  _BossAnimKey _currentAnimKey = _BossAnimKey.idle;

  _BossState _state = _BossState.intro;
  double _stateTimer = 1.2;
  double _attackCooldown = 1.6;
  double _hitFlashTimer = 0;
  double _pulseTime = 0;
  int _attackCycleIndex = 0;
  final Vector2 _chargeDir = Vector2(1, 0);
  bool isDead = false;
  double _deathTimer = 0.0;
  final _conduits = [_Conduit(), _Conduit()];
  final _aimTarget = Vector2.zero();
  double _exposedLeft = 0;
  double _safeAngle = 0;
  int _pattern = 0;
  int get activeConduits =>
      (_conduits[0].hp > 0 ? 1 : 0) + (_conduits[1].hp > 0 ? 1 : 0);
  bool get isExposed =>
      stage.mechanic == BossMechanic.labConduits &&
      activeConduits == 0 &&
      _state != _BossState.intro;
  String get mechanicHint => switch (stage.mechanic) {
    BossMechanic.examMarks => 'Né dấu chấm đỏ trước khi chúng phát nổ',
    BossMechanic.dragonDive =>
      _pattern == 0
          ? 'Tránh quạt lửa trước mặt rồng'
          : 'Né đường bổ nhào; tránh vùng lửa còn lại',
    BossMechanic.labConduits =>
      _state == _BossState.intro
          ? 'Chuẩn bị phá 2 trụ bảo vệ'
          : activeConduits > 0
          ? 'Phá $activeConduits trụ xanh để lộ lõi'
          : 'Lõi đã lộ: tấn công boss!',
    BossMechanic.finalVerdict =>
      _pattern == 0
          ? 'Đi theo khe xanh để né vòng đạn'
          : 'Rời vòng cảnh báo hoặc Dash qua sóng',
  };
  Vector2 get aimTarget {
    if (activeConduits == 0) return position;
    final player = game.player;
    double nearest = double.infinity;
    for (var i = 0; i < 2; i++) {
      final n = _conduits[i];
      if (n.hp <= 0) continue;
      final dx = n.x - (player?.position.x ?? position.x),
          dy = n.y - (player?.position.y ?? position.y);
      if (dx * dx + dy * dy < nearest) {
        nearest = dx * dx + dy * dy;
        _aimTarget.setValues(n.x, n.y);
      }
    }
    return _aimTarget;
  }

  static final Paint _nodeStroke = Paint()
    ..color = GameConstants.pixelCyan
    ..style = PaintingStyle.stroke
    ..strokeWidth = 3;
  static final Paint _nodeFill = Paint()..color = GameConstants.pixelInk;
  static final Paint _safePaint = Paint()
    ..color = GameConstants.pixelEmerald
    ..style = PaintingStyle.stroke
    ..strokeWidth = 7;
  static final Paint _nodeHp = Paint()..color = GameConstants.pixelCyan;

  // Toàn bộ Paint tái sử dụng
  static final Paint _spritePaintTemplate = Paint()
    ..filterQuality = FilterQuality.none;
  final Paint _auraFillPaint = Paint();
  final Paint _auraStrokePaint = Paint()..style = PaintingStyle.stroke;
  final Paint _radialTelegraphPaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 4.0
    ..color = GameConstants.accentColor.withValues(alpha: 0.85);
  final Paint _chargeTelegraphPaint = Paint()
    ..color = GameConstants.hudDangerColor.withValues(alpha: 0.75)
    ..strokeWidth = 10.0
    ..strokeCap = StrokeCap.round;

  final Vector2 _shadowPos = Vector2.zero();
  final Vector2 _shadowSize = Vector2.zero();

  bool get isEnraged =>
      hp <= maxHp * (game.runMode.name == 'resit' ? .75 : .55);
  bool get isFlying => stage.bossFlies;
  double get contactDamage => (isEnraged ? 30.0 : 24.0) * math.sqrt(strength);

  BossComponent({
    required super.position,
    required this.stage,
    this.savedState,
    double strength = 1,
  }) : strength = savedState == null
           ? strength
           : savedState.number('maxHp', stage.bossMaxHp) / stage.bossMaxHp,
       maxHp =
           savedState?.number('maxHp', stage.bossMaxHp) ??
           stage.bossMaxHp * strength,
       hp =
           savedState?.number('hp', stage.bossMaxHp) ??
           stage.bossMaxHp * strength,
       super(
         size: Vector2.all(GameConstants.bossSize),
         anchor: Anchor.center,
         priority: 12,
       ) {
    // Bóng chân Boss tỉ lệ theo bossSize (rộng ~72%, cao ~14% thân Boss)
    _shadowSize.setValues(size.x * 0.72, size.y * 0.14);
    _shadowPos.setValues(
      (size.x - _shadowSize.x) * 0.5,
      size.y - _shadowSize.y * 0.9 + (isFlying ? size.y * 0.22 : 0),
    );
  }

  @override
  FutureOr<void> onLoad() async {
    await super.onLoad();
    _anims = await game.spriteCache.buildBossAnimations(
      images: game.images,
      baseFlamePath: stage.flameBossPath,
    );

    _animComponent = SpriteAnimationComponent(
      animation: _anims!.idle,
      size: size,
      anchor: Anchor.center,
      position: Vector2(size.x * 0.5, size.y * 0.5),
      paint: Paint()..filterQuality = FilterQuality.none,
    );
    add(_animComponent!);

    add(
      CircleHitbox(
        radius: (size.x * GameConstants.bossHitboxRatio) * 0.5,
        anchor: Anchor.center,
        position: Vector2(size.x * 0.5, size.y * 0.5),
      )..collisionType = CollisionType.passive,
    );

    scale.setValues(0.35, 0.35);
    game.updateBossHud(hp, maxHp);
    game.bossHintNotifier.value = mechanicHint;
    _restoreCheckpoint();
  }

  Map<String, dynamic> checkpoint() => {
    'hp': hp,
    'maxHp': maxHp,
    'x': x,
    'y': y,
    'state': _state.name,
    'timer': _stateTimer,
    'attackCd': _attackCooldown,
    'pulse': _pulseTime,
    'cycle': _attackCycleIndex,
    'chargeX': _chargeDir.x,
    'chargeY': _chargeDir.y,
    'exposed': _exposedLeft,
    'safeAngle': _safeAngle,
    'pattern': _pattern,
    'scale': scale.x,
    'animation': _currentAnimKey.name,
    'conduits': [
      for (final c in _conduits)
        {'x': c.x, 'y': c.y, 'hp': c.hp, 'maxHp': c.maxHp},
    ],
  };
  void _restoreCheckpoint() {
    final d = savedState;
    if (d == null) return;
    hp = d.number('hp', maxHp).clamp(.01, maxHp);
    _state = _BossState.values.firstWhere(
      (s) => s.name == d['state'],
      orElse: () => _BossState.intro,
    );
    _stateTimer = d.number('timer', .7);
    _attackCooldown = d.number('attackCd', 1.6);
    _pulseTime = d.number('pulse');
    _attackCycleIndex = d.number('cycle').toInt();
    _chargeDir.setValues(d.number('chargeX', 1), d.number('chargeY'));
    _exposedLeft = d.number('exposed');
    _safeAngle = d.number('safeAngle');
    _pattern = d.number('pattern').toInt();
    scale.setAll(d.number('scale', 1).clamp(.35, 1));
    final nodes = d.records('conduits');
    for (var i = 0; i < nodes.length && i < 2; i++) {
      final c = _conduits[i], row = nodes[i];
      c.x = row.number('x');
      c.y = row.number('y');
      c.hp = row.number('hp');
      c.maxHp = row.number('maxHp', 70);
    }
    final anim = _BossAnimKey.values.firstWhere(
      (a) => a.name == d['animation'],
      orElse: () => _BossAnimKey.idle,
    );
    _currentAnimKey = _BossAnimKey.death;
    _setAnimKey(anim);
    game.updateBossHud(hp, maxHp);
    game.bossHintNotifier.value = mechanicHint;
  }

  void _setAnimKey(_BossAnimKey key) {
    if (_currentAnimKey == key || _animComponent == null || _anims == null) {
      return;
    }
    _currentAnimKey = key;
    switch (key) {
      case _BossAnimKey.idle:
        _animComponent!.animation = _anims!.idle;
        break;
      case _BossAnimKey.attack:
        _animComponent!.animation = _anims!.attack;
        break;
      case _BossAnimKey.phase2:
        _animComponent!.animation = _anims!.phase2;
        break;
      case _BossAnimKey.hit:
        _animComponent!.animation = _anims!.hit;
        break;
      case _BossAnimKey.death:
        _animComponent!.animation = _anims!.death;
        break;
    }
  }

  void takeDamage(double amount) {
    if (isDead || _state == _BossState.intro || game.isBossCinematicActive) {
      return;
    }
    final effectiveDamage =
        amount * (activeConduits > 0 ? 0.2 : (isExposed ? 1.25 : 1));
    hp = math.max(0.0, hp - effectiveDamage);
    _hitFlashTimer = 0.08;
    game.updateBossHud(hp, maxHp);

    game.spawnHitParticles(
      x: position.x,
      y: position.y,
      color: GameConstants.pixelWhite,
      count: 4,
      speed: 120.0,
      size: 4.0,
    );
    game.spawnDamageNumber(
      x: position.x,
      y: position.y - 36.0,
      amount: effectiveDamage.round(),
      color: GameConstants.pixelGold,
    );

    if (hp <= 0) {
      isDead = true;
      _deathTimer = 0.55;
      game.bossHintNotifier.value = '';
      _setAnimKey(_BossAnimKey.death);
      game.spawnHitParticles(
        x: position.x,
        y: position.y,
        color: GameConstants.hudDangerColor,
        count: 14,
        speed: 190.0,
        size: 6.0,
        life: 0.38,
      );
      game.onBossDefeated(position.clone());
    }
  }

  @override
  void renderTree(Canvas canvas) {
    final half = size.x * 1.1;
    if (!game.isVisibleInCamera(position.x, position.y, half, half)) {
      bool nodeVisible = false;
      for (var i = 0; i < 2; i++) {
        final n = _conduits[i];
        if (n.hp > 0 && game.isVisibleInCamera(n.x, n.y, 35, 35)) {
          nodeVisible = true;
        }
      }
      if (!nodeVisible) return;
    }
    super.renderTree(canvas);
  }

  @override
  void render(Canvas canvas) {
    final center = Offset(size.x * 0.5, size.y * 0.5);
    final auraRadius = size.x * (0.52 + math.sin(_pulseTime * 4.5) * 0.04);
    final auraColor = isEnraged
        ? GameConstants.hudDangerColor
        : stage.themeColor;

    _auraFillPaint.color = auraColor.withValues(alpha: isEnraged ? 0.28 : 0.20);
    canvas.drawCircle(center, auraRadius, _auraFillPaint);

    _auraStrokePaint
      ..strokeWidth = isEnraged ? 4.5 : 3.0
      ..color = auraColor.withValues(alpha: 0.78);
    canvas.drawCircle(center, auraRadius, _auraStrokePaint);

    final shadow = game.sharedShadowSprite;
    if (shadow != null) {
      shadow.render(
        canvas,
        position: _shadowPos,
        size: _shadowSize,
        overridePaint: _spritePaintTemplate,
      );
    }

    for (var i = 0; i < 2; i++) {
      final n = _conduits[i];
      if (n.hp <= 0 || isDead) continue;
      final point = Offset(
        n.x - position.x + size.x * 0.5,
        n.y - position.y + size.y * 0.5,
      );
      canvas.drawLine(center, point, _nodeStroke);
      canvas.drawCircle(point, 22, _nodeFill);
      canvas.drawCircle(point, 22, _nodeStroke);
      canvas.drawRect(
        Rect.fromLTWH(point.dx - 15, point.dy - 4, 30 * n.hp / n.maxHp, 8),
        _nodeHp,
      );
    }
    if (isDead) return;
    if (_state == _BossState.radialTelegraph) {
      if (stage.mechanic == BossMechanic.finalVerdict && _pattern == 0) {
        canvas.drawArc(
          Rect.fromCircle(center: center, radius: size.x * 0.8),
          _safeAngle - 0.48,
          0.96,
          false,
          _safePaint,
        );
      }
      final t = (1.0 - (_stateTimer / 0.9)).clamp(0.0, 1.0);
      canvas.drawCircle(
        center,
        size.x * (0.55 + t * 0.35),
        _radialTelegraphPaint,
      );
    } else if (_state == _BossState.intro) {
      // Vòng ma pháp triệu hồi phát sáng đỏ-vàng mở rộng khi Boss xuất hiện
      final t = (1.0 - (_stateTimer / 1.2)).clamp(0.0, 1.0);
      final ringR = size.x * (0.42 + t * 0.45);
      canvas.drawCircle(center, ringR, _radialTelegraphPaint);
      canvas.drawCircle(center, ringR * 0.72, _auraStrokePaint);
    } else if (_state == _BossState.chargeTelegraph) {
      final end = Offset(
        center.dx + _chargeDir.x * 260.0,
        center.dy + _chargeDir.y * 260.0,
      );
      canvas.drawLine(center, end, _chargeTelegraphPaint);
    }
  }

  @override
  void update(double dt) {
    final oldX = position.x, oldY = position.y;
    super.update(dt);
    if (isDead) {
      _deathTimer -= dt;
      final fade = (_deathTimer / 0.55).clamp(0.0, 1.0);
      scale.setValues(0.72 + 0.28 * fade, 0.72 + 0.28 * fade);
      if (_deathTimer <= 0) {
        removeFromParent();
      }
      return;
    }
    if (game.isGameOver || game.isVictory) {
      return;
    }

    _pulseTime += dt;
    if (stage.mechanic == BossMechanic.labConduits &&
        _state != _BossState.intro &&
        activeConduits == 0) {
      _exposedLeft -= dt;
      if (_exposedLeft <= 0) _spawnConduits();
    }
    if (isFlying) {
      final wave = math.sin(_pulseTime * 3.2);
      _animComponent?.position.y = size.y * 0.5 + wave * 5;
      _animComponent?.angle = math.sin(_pulseTime * 1.6) * 0.025;
      _shadowSize.x = size.x * (0.65 + wave * 0.025);
      _shadowPos.x = (size.x - _shadowSize.x) * 0.5;
    }

    final isAttackingState =
        _state == _BossState.radialTelegraph ||
        _state == _BossState.chargeTelegraph ||
        _state == _BossState.charging;

    if (_hitFlashTimer > 0) {
      _hitFlashTimer -= dt;
      _setAnimKey(_BossAnimKey.hit);
    } else if (isAttackingState) {
      _setAnimKey(_BossAnimKey.attack);
    } else if (isEnraged) {
      _setAnimKey(_BossAnimKey.phase2);
    } else {
      _setAnimKey(_BossAnimKey.idle);
    }

    final player = game.player;
    if (player == null || !player.isMounted) {
      return;
    }

    final dx = player.position.x - position.x;
    final dy = player.position.y - position.y;
    final distSq = dx * dx + dy * dy;

    switch (_state) {
      case _BossState.intro:
        _stateTimer -= dt;
        final t = (1.0 - (_stateTimer / 1.2)).clamp(0.0, 1.0);
        final eased = Curves.easeOutBack.transform(t);
        final s = 0.22 + 0.78 * eased;
        scale.setValues(s, s);
        if (_stateTimer <= 0) {
          scale.setValues(1.0, 1.0);
          _state = _BossState.chase;
          if (stage.mechanic == BossMechanic.labConduits) _spawnConduits();
          game.triggerScreenShake(intensity: 10.0, duration: 0.3);
        }
        return;

      case _BossState.chase:
        // Đứng yên hoàn toàn khi cảnh quay camera Boss / hậu thoại đang chạy
        if (game.isBossCinematicActive) {
          return;
        }
        if (distSq > 16.0) {
          final invDist = 1.0 / math.sqrt(distSq);
          final dirX = dx * invDist;
          final dirY = dy * invDist;
          final chaseSpeed =
              (stage.mechanic == BossMechanic.labConduits
                  ? (activeConduits > 0 ? 0.0 : 70.0)
                  : (isEnraged ? 120.0 : 94.0)) *
              1.5;
          position.x += dirX * chaseSpeed * dt;
          position.y += dirY * chaseSpeed * dt;

          // Hướng trái = lật ngang
          if (_animComponent != null && dirX.abs() > 0.05) {
            final desiredScaleX = dirX < 0 ? -1.0 : 1.0;
            if (_animComponent!.scale.x != desiredScaleX) {
              _animComponent!.scale.x = desiredScaleX;
            }
          }
        }

        _attackCooldown -= dt * 1.5;
        if (_attackCooldown <= 0) {
          _triggerNextAttack(dx, dy, distSq);
        }
        break;

      case _BossState.radialTelegraph:
        _stateTimer -= dt;
        if (_stateTimer <= 0) {
          switch (stage.mechanic) {
            case BossMechanic.examMarks:
              _fireExamCross();
            case BossMechanic.dragonDive:
              _fireAimedSpread(_chargeDir.x, _chargeDir.y);
            case BossMechanic.labConduits:
              _fireAimedSpread(_chargeDir.x, _chargeDir.y);
            case BossMechanic.finalVerdict:
              if (_pattern == 0) _fireVerdict();
          }
          _state = _BossState.chase;
          _attackCooldown = (isEnraged ? 1.7 : 2.7) / math.sqrt(strength);
        }
        break;

      case _BossState.chargeTelegraph:
        _stateTimer -= dt;
        if (_stateTimer <= 0) {
          _state = _BossState.charging;
          _stateTimer = 0.44;
          game.combatFields.fire(position.x, position.y);
        }
        break;

      case _BossState.charging:
        _stateTimer -= dt;
        final chargeSpeed = (isEnraged ? 450.0 : 380.0) * 1.5;
        position.x += _chargeDir.x * chargeSpeed * dt;
        position.y += _chargeDir.y * chargeSpeed * dt;
        if (_stateTimer <= 0) {
          game.combatFields.fire(position.x, position.y);
          _state = _BossState.chase;
          _attackCooldown = (isEnraged ? 1.3 : 2.0) / math.sqrt(strength);
        }
        break;
    }

    _clampWithinArena();
    if (!isFlying) game.arena.resolve(this, oldX, oldY, size.x * .3);
  }

  void _triggerNextAttack(double dx, double dy, double distSq) {
    _pattern = _attackCycleIndex++ % 2;
    if (distSq > 0.0001) {
      final inv = 1 / math.sqrt(distSq);
      _chargeDir.setValues(dx * inv, dy * inv);
    }
    final p = game.player!;
    _state = _BossState.radialTelegraph;
    _stateTimer = 0.9;
    switch (stage.mechanic) {
      case BossMechanic.examMarks:
        for (var i = -1; i <= 1; i++) {
          game.combatFields.blast(
            p.position.x + i * 95,
            p.position.y + (_pattern == 0 ? 0 : i * 70),
            radius: isEnraged ? 68 : 58,
          );
        }
      case BossMechanic.dragonDive:
        if (_pattern == 1) {
          _state = _BossState.chargeTelegraph;
          _stateTimer = 0.75;
        } else {
          _stateTimer = 0.65;
        }
      case BossMechanic.labConduits:
        const margin = GameConstants.arenaPlayableMargin + 24;
        game.combatFields.lane(
          margin,
          p.position.y,
          GameConstants.arenaWidth - margin,
          p.position.y,
        );
        game.combatFields.lane(
          p.position.x,
          margin,
          p.position.x,
          GameConstants.arenaHeight - margin,
        );
      case BossMechanic.finalVerdict:
        _safeAngle = math.atan2(dy, dx);
        if (_pattern == 1) game.combatFields.shockwave(position.x, position.y);
    }
    game.bossHintNotifier.value = mechanicHint;
  }

  void _fireExamCross() {
    for (var i = 0; i < 8; i++) {
      final angle = i * math.pi / 4 + _pattern * math.pi / 8;
      game.spawnBullet(
        x: position.x,
        y: position.y,
        dirX: math.cos(angle),
        dirY: math.sin(angle),
        damage: 14,
        speed: isEnraged ? 255 : 215,
        color: stage.themeColor,
        maxDistance: 650,
        isEnemyBullet: true,
        bulletRadius: 8,
      );
    }
  }

  void _fireVerdict() {
    final count = isEnraged ? 22 : 18;
    for (var i = 0; i < count; i++) {
      final angle = i * math.pi * 2 / count + _attackCycleIndex * 0.17;
      final difference = math
          .atan2(math.sin(angle - _safeAngle), math.cos(angle - _safeAngle))
          .abs();
      if (difference < 0.48) continue;
      game.spawnBullet(
        x: position.x,
        y: position.y,
        dirX: math.cos(angle),
        dirY: math.sin(angle),
        damage: 18,
        speed: isEnraged ? 265 : 225,
        color: stage.themeColor,
        maxDistance: 720,
        isEnemyBullet: true,
        bulletRadius: 9,
      );
    }
  }

  void _spawnConduits() {
    const margin = GameConstants.arenaPlayableMargin + 35;
    // Neo trụ ngoài thân boss; ở sát tường chuyển trụ còn lại sang trục dọc.
    const offsets = [
      (-130.0, 40.0),
      (130.0, 40.0),
      (0.0, -130.0),
      (0.0, 130.0),
    ];
    var placed = 0;
    for (final (dx, dy) in offsets) {
      final x = position.x + dx, y = position.y + dy;
      if (x < margin ||
          x > GameConstants.arenaWidth - margin ||
          y < margin ||
          y > GameConstants.arenaHeight - margin) {
        continue;
      }
      final n = _conduits[placed++];
      n.x = x;
      n.y = y;
      n.maxHp = isEnraged ? 90 : 70;
      n.hp = n.maxHp;
      if (placed == 2) break;
    }
    game.bossHintNotifier.value = mechanicHint;
  }

  void _hitConduit(_Conduit n, double damage) {
    n.hp = math.max(0, n.hp - damage);
    game.spawnDamageNumber(
      x: n.x,
      y: n.y - 25,
      amount: damage.round(),
      color: GameConstants.pixelCyan,
    );
    if (n.hp <= 0) {
      game.spawnHitParticles(
        x: n.x,
        y: n.y,
        color: GameConstants.pixelCyan,
        count: 5,
      );
      if (activeConduits == 0) {
        _exposedLeft = 6;
      }
      game.bossHintNotifier.value = mechanicHint;
    }
  }

  bool hitConduitsAlongSegment(
    double ax,
    double ay,
    double bx,
    double by,
    double damage,
    double padding,
  ) {
    if (isDead || _state == _BossState.intro || game.isBossCinematicActive) {
      return false;
    }
    bool hit = false;
    for (var i = 0; i < 2; i++) {
      final n = _conduits[i];
      if (n.hp > 0 &&
          CombatFieldLayer.segmentHitsCircle(
            ax,
            ay,
            bx,
            by,
            n.x,
            n.y,
            22 + padding,
          )) {
        _hitConduit(n, damage);
        hit = true;
      }
    }
    return hit;
  }

  bool hitConduitsInCircle(double x, double y, double radius, double damage) {
    if (isDead || _state == _BossState.intro || game.isBossCinematicActive) {
      return false;
    }
    bool hit = false;
    for (var i = 0; i < 2; i++) {
      final n = _conduits[i];
      final dx = n.x - x, dy = n.y - y;
      if (n.hp > 0 && dx * dx + dy * dy <= (radius + 22) * (radius + 22)) {
        _hitConduit(n, damage);
        hit = true;
      }
    }
    return hit;
  }

  void hitConduitsInArc(
    double x,
    double y,
    double aimX,
    double aimY,
    double radius,
    double minCos,
    double damage,
  ) {
    if (isDead || _state == _BossState.intro || game.isBossCinematicActive) {
      return;
    }
    for (var i = 0; i < 2; i++) {
      final n = _conduits[i];
      final dx = n.x - x, dy = n.y - y, d = dx * dx + dy * dy;
      if (n.hp > 0 &&
          d <= (radius + 22) * (radius + 22) &&
          (d < 26 * 26 || (dx * aimX + dy * aimY) / math.sqrt(d) >= minCos)) {
        _hitConduit(n, damage);
      }
    }
  }

  void _fireAimedSpread(double dx, double dy) {
    final baseAngle = math.atan2(dy, dx);
    final count = isEnraged ? 5 : 3;
    const spreadStep = 0.24;
    final startAngle = baseAngle - spreadStep * (count - 1) / 2;
    final bulletSpeed = isEnraged ? 340.0 : 290.0;

    for (int i = 0; i < count; i++) {
      final a = startAngle + spreadStep * i;
      game.spawnBullet(
        x: position.x,
        y: position.y,
        dirX: math.cos(a),
        dirY: math.sin(a),
        damage: 18.0,
        speed: bulletSpeed,
        color: GameConstants.accentColor,
        maxDistance: 740.0,
        isEnemyBullet: true,
        bulletRadius: 10.5,
      );
    }
  }

  void _clampWithinArena() {
    final halfSize = size.x * 0.42;
    final minBound = GameConstants.arenaPlayableMargin + halfSize;
    final maxBoundX =
        GameConstants.arenaWidth - GameConstants.arenaPlayableMargin - halfSize;
    final maxBoundY =
        GameConstants.arenaHeight -
        GameConstants.arenaPlayableMargin -
        halfSize;
    position.x = position.x.clamp(minBound, maxBoundX);
    position.y = position.y.clamp(minBound, maxBoundY);
  }
}
