import 'dart:math' as math;

import 'package:flame/components.dart';
import 'package:flutter/material.dart';

import '../constants.dart';
import '../game/huit_game.dart';
import '../models/player_class.dart';
import '../models/run_features.dart';
import '../models/weapon_config.dart';
import '../services/audio_settings_service.dart';

enum _FieldKind { turret, healing, shield, blast, fire, lane, shockwave }

class _Field {
  bool active = false;
  _FieldKind kind = _FieldKind.blast;
  double x = 0, y = 0, endX = 0, endY = 0, radius = 0;
  double warning = 0, life = 0, duration = 0, tick = 0, damage = 0;
  bool hitPlayer = false;
  final Paint fill = Paint();
  final Paint stroke = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 2;
  final Vector2 spritePosition = Vector2.zero();
}

class _BoltSegment {
  bool active = false;
  double x1 = 0, y1 = 0, x2 = 0, y2 = 0;
  double life = 0, duration = 0.24;
  bool isPrimary = true;
}

class _SpriteVfx {
  bool active = false;
  double x = 0, y = 0, size = 80;
  double life = 0, duration = 0.32;
  bool isNova = false;
}

/// Một lớp cố định cho kỹ năng, sách hộ vệ và cảnh báo boss.
/// Slot 0 dành cho người chơi; 9 slot còn lại cho boss. Không sinh component
/// theo nhịp đòn đánh, không quét world.children, không nạp ảnh trong update.
class CombatFieldLayer extends PositionComponent
    with HasGameReference<HuitDeadlineGame> {
  static const capacity = 10;
  final _fields = List.generate(capacity, (_) => _Field());
  final _push = Vector2.zero();
  final _bookPositions = [Vector2.zero(), Vector2.zero(), Vector2.zero()];
  // Sách nhỏ lại 20% so với 48px -> 38.4px
  final _bookSize = Vector2.all(38.4);
  final _turretSize = Vector2.all(38);
  final Paint _spritePaint = Paint()..filterQuality = FilterQuality.none;
  final Paint _lightningGlowPaint = Paint()
    ..color = const Color(0x990077FF)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 7.5
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  final Paint _lightningPaint = Paint()
    ..color = GameConstants.pixelCyan
    ..style = PaintingStyle.stroke
    ..strokeWidth = 3.8
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  final Paint _lightningChainPaint = Paint()
    ..color = GameConstants.pixelGold
    ..style = PaintingStyle.stroke
    ..strokeWidth = 3.0
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  final Paint _lightningCorePaint = Paint()
    ..color = GameConstants.pixelWhite
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.8
    ..strokeCap = StrokeCap.round;
  final Paint _novaPaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 3.0;
  Sprite? _book;
  Sprite? _laptop;
  List<Sprite> _lightningFrames = const [];
  List<Sprite> _novaFrames = const [];
  final _boltSegments = List.generate(8, (_) => _BoltSegment());
  final _spriteEffects = List.generate(14, (_) => _SpriteVfx());
  final _vfxPos = Vector2.zero();
  final _vfxSize = Vector2.zero();
  double _orbitPhase = 0, _orbitTick = 0;
  double _lightningTimer = 0.8;
  final List<(double x, double y)> _pendingNovas = [];
  bool _drainingNovas = false;
  int get activeCount => _fields.where((f) => f.active).length;
  int get warningCount =>
      _fields.where((f) => f.active && f.warning > 0).length;

  CombatFieldLayer() : super(priority: 8);

  Map<String, dynamic> checkpoint() => {
    'orbit': _orbitPhase,
    'orbitTick': _orbitTick,
    'fields': [
      for (var i = 0; i < _fields.length; i++)
        if (_fields[i].active)
          {
            'slot': i,
            'kind': _fields[i].kind.name,
            'x': _fields[i].x,
            'y': _fields[i].y,
            'endX': _fields[i].endX,
            'endY': _fields[i].endY,
            'radius': _fields[i].radius,
            'warning': _fields[i].warning,
            'life': _fields[i].life,
            'duration': _fields[i].duration,
            'tick': _fields[i].tick,
            'damage': _fields[i].damage,
            'hit': _fields[i].hitPlayer,
          },
    ],
  };
  void restoreCheckpoint(Map<String, dynamic> data) {
    for (final f in _fields) {
      f.active = false;
    }
    _orbitPhase = data.number('orbit');
    _orbitTick = data.number('orbitTick');
    for (final d in data.records('fields').take(capacity)) {
      final kind = _FieldKind.values.firstWhere(
        (k) => k.name == d['kind'],
        orElse: () => _FieldKind.blast,
      );
      final player = d.number('slot').toInt() == 0;
      final index = player ? 0 : _fields.indexWhere((f) => !f.active);
      if (index < 0) continue;
      if (!_spawn(
        kind,
        d.number('x'),
        d.number('y'),
        d.number('radius'),
        d.number('warning'),
        d.number('life'),
        d.number('damage'),
        player: player,
        endX: d.number('endX'),
        endY: d.number('endY'),
      )) {
        continue;
      }
      final f = _fields[index];
      f.duration = d.number('duration');
      f.tick = d.number('tick');
      f.hitPlayer = d['hit'] == true;
    }
  }

  void clearBossHazards() {
    for (var i = 1; i < capacity; i++) {
      _fields[i].active = false;
    }
  }

  @override
  Future<void> onLoad() async {
    _book = Sprite(game.images.fromCache(GameConstants.weaponTextbookPath));
    _laptop = Sprite(game.images.fromCache(GameConstants.weaponLaptopPath));
    _lightningFrames = _sliceVfxFromCache(GameConstants.vfxLightningSheetPath);
    _novaFrames = _sliceVfxFromCache(GameConstants.vfxNovaSheetPath);
  }

  List<Sprite> _sliceVfxFromCache(String path) {
    try {
      final sheet = game.images.fromCache(path);
      final cell = sheet.height.toDouble();
      final cols = (sheet.width ~/ cell.round()).clamp(1, 8);
      return List<Sprite>.generate(
        cols,
        (i) => Sprite(
          sheet,
          srcPosition: Vector2(i * cell, 0),
          srcSize: Vector2(cell, cell),
        ),
      );
    } catch (_) {
      return const [];
    }
  }

  void _spawnBolt(
    double x1,
    double y1,
    double x2,
    double y2, {
    bool isPrimary = true,
  }) {
    for (final s in _boltSegments) {
      if (!s.active) {
        s
          ..active = true
          ..x1 = x1
          ..y1 = y1
          ..x2 = x2
          ..y2 = y2
          ..life = 0.26
          ..duration = 0.26
          ..isPrimary = isPrimary;
        return;
      }
    }
  }

  void _spawnSpriteVfx(
    double x,
    double y, {
    required double size,
    required double duration,
    required bool isNova,
  }) {
    _SpriteVfx? slot;
    for (final s in _spriteEffects) {
      if (!s.active) {
        slot = s;
        break;
      }
    }
    slot ??= _spriteEffects.first;
    slot
      ..active = true
      ..x = x
      ..y = y
      ..size = size
      ..life = duration
      ..duration = duration
      ..isNova = isNova;
  }

  bool _spawn(
    _FieldKind kind,
    double x,
    double y,
    double radius,
    double warning,
    double life,
    double damage, {
    bool player = false,
    double? endX,
    double? endY,
  }) {
    _Field? f;
    if (player) {
      f = _fields[0];
    } else {
      for (var i = 1; i < capacity; i++) {
        if (!_fields[i].active) {
          f = _fields[i];
          break;
        }
      }
    }
    if (f == null) return false;
    const margin = GameConstants.arenaPlayableMargin + 24;
    f
      ..active = true
      ..kind = kind
      ..x = x.clamp(margin, GameConstants.arenaWidth - margin)
      ..y = y.clamp(margin, GameConstants.arenaHeight - margin)
      ..radius = radius
      ..warning = warning
      ..life = life
      ..duration = life
      ..damage = damage
      ..tick = 0
      ..hitPlayer = false
      ..endX = endX ?? x
      ..endY = endY ?? y;
    final color = player
        ? game.selectedClass.themeColor
        : GameConstants.hudDangerColor;
    f.fill.color = color.withValues(alpha: 0.12);
    f.stroke.color = color.withValues(alpha: 0.85);
    f.stroke.strokeWidth = 2;
    return true;
  }

  bool activateSkill(ClassSkill skill) {
    final p = game.player;
    if (p == null) return false;
    if (skill == ClassSkill.it) {
      final muzzle = p.weaponMuzzlePosition;
      final dx = muzzle.x - p.position.x, dy = muzzle.y - p.position.y;
      final distance = math.sqrt(dx * dx + dy * dy);
      final ux = distance > 0.001 ? dx / distance : 1.0;
      final uy = distance > 0.001 ? dy / distance : 0.0;
      const margin = GameConstants.arenaPlayableMargin + 24;
      var x = (p.position.x + ux * 70).clamp(
        margin,
        GameConstants.arenaWidth - margin,
      );
      var y = (p.position.y + uy * 70).clamp(
        margin,
        GameConstants.arenaHeight - margin,
      );
      if ((x - p.position.x) * (x - p.position.x) +
              (y - p.position.y) * (y - p.position.y) <
          45 * 45) {
        x = p.position.x - ux * 70;
        y = p.position.y - uy * 70;
      }
      final ok = _spawn(
        _FieldKind.turret,
        x,
        y,
        28,
        0,
        skill.duration,
        16,
        player: true,
      );
      if (ok) AudioSettingsService.instance.playSkill();
      return ok;
    }
    final food = skill == ClassSkill.food;
    final ok = _spawn(
      food ? _FieldKind.healing : _FieldKind.shield,
      p.position.x,
      p.position.y,
      food ? 90 : 55,
      0,
      skill.duration,
      food ? 6 : 12,
      player: true,
    );
    if (ok) AudioSettingsService.instance.playSkill();
    return ok;
  }

  bool blast(double x, double y, {double radius = 62, double damage = 20}) =>
      _spawn(_FieldKind.blast, x, y, radius, 0.85, 0.18, damage);
  bool fire(double x, double y) =>
      _spawn(_FieldKind.fire, x, y, 54, 0.6, 3, 12);
  bool lane(double x, double y, double endX, double endY) =>
      _spawn(_FieldKind.lane, x, y, 13, 0.9, 0.3, 22, endX: endX, endY: endY);
  bool shockwave(double x, double y) =>
      _spawn(_FieldKind.shockwave, x, y, 180, 0.9, 0.65, 24);

  void _damageCircle(
    double x,
    double y,
    double radius,
    double damage, {
    bool slow = false,
  }) {
    // Sao chép danh sách quái trước khi gây sát thương để tránh RangeError / ConcurrentModificationError
    // khi quái chết và bị unregisterEnemy hoặc kích hoạt nổ lan dây chuyền.
    final snapshot = List.of(game.enemies);
    for (final e in snapshot) {
      if (!e.isMounted || e.isDead || e.isVanishing) continue;
      final dx = e.position.x - x, dy = e.position.y - y;
      final r = radius + e.size.x * 0.4;
      if (dx * dx + dy * dy > r * r) continue;
      _push.setValues(dx, dy);
      e.takeDamage(damage, _push, knockbackDistance: 2);
      if (slow && !e.isDead) e.slowFor(0.7);
    }
    final b = game.boss;
    if (b != null && !b.isDead) {
      b.hitConduitsInCircle(x, y, radius, damage);
      final dx = b.position.x - x, dy = b.position.y - y;
      final r = radius + b.size.x * GameConstants.bossHitboxRatio * 0.5;
      if (dx * dx + dy * dy <= r * r) b.takeDamage(damage);
    }
  }

  void _turretFire(_Field f) {
    double tx = 0, ty = 0, nearest = 420 * 420;
    bool found = false;
    for (var i = 0; i < game.enemies.length; i++) {
      final e = game.enemies[i];
      if (!e.isMounted || e.isDead || e.isVanishing) continue;
      final dx = e.position.x - f.x, dy = e.position.y - f.y;
      final d = dx * dx + dy * dy;
      if (d < nearest &&
          !game.arena.blocksShot(f.x, f.y, e.position.x, e.position.y)) {
        nearest = d;
        tx = e.position.x;
        ty = e.position.y;
        found = true;
      }
    }
    final boss = game.boss;
    if (boss != null && !boss.isDead) {
      final target = boss.aimTarget;
      final dx = target.x - f.x, dy = target.y - f.y;
      if (dx * dx + dy * dy < nearest &&
          !game.arena.blocksShot(f.x, f.y, target.x, target.y)) {
        tx = target.x;
        ty = target.y;
        found = true;
      }
    }
    if (!found) return;
    game.spawnBullet(
      x: f.x,
      y: f.y,
      dirX: tx - f.x,
      dirY: ty - f.y,
      damage: f.damage * game.player!.damageMultiplier,
      speed: 510,
      color: GameConstants.pixelCyan,
      maxDistance: 450,
      isEnemyBullet: false,
      visualStyle: BulletVisualStyle.penInk,
      bulletRadius: 6,
      remainingBounces: game.player!.hasUpgrade(RunUpgrade.ricochet) ? 1 : 0,
    );
  }

  void _updateOrbit(double dt) {
    final p = game.player!;
    if (!p.hasUpgrade(RunUpgrade.orbit)) return;
    // 3 sách kích thước 38.4px, bán kính 61.44px, quay 5.0 rad/s và gây sát thương toàn vùng từ nhân vật ra mép ngoài sách
    _orbitPhase = (_orbitPhase + dt * 5.0) % (math.pi * 2);
    const count = 3;
    const orbitRadius = 61.44;
    const stepAngle = (math.pi * 2) / count;
    for (var i = 0; i < count; i++) {
      final angle = _orbitPhase + i * stepAngle;
      _bookPositions[i].setValues(
        p.position.x + math.cos(angle) * orbitRadius,
        p.position.y + math.sin(angle) * orbitRadius,
      );
    }
    _orbitTick -= dt;
    if (_orbitTick > 0) return;
    _orbitTick = 0.55;
    _damageCircle(
      p.position.x,
      p.position.y,
      orbitRadius + 21.0,
      12 * p.damageMultiplier,
    );
    if (p.hasStudyCircle) p.restoreBrainpower(1);
  }

  /// Sét đánh phòng Lab: mỗi 3 giây giật sét 1 mục tiêu gần nhất (28 ST),
  /// sau đó lan tối đa 5 mục tiêu gần vật đầu tiên với 50% sát thương (14 ST).
  void _updateLabLightning(double dt) {
    for (final s in _boltSegments) {
      if (s.active) {
        s.life -= dt;
        if (s.life <= 0) s.active = false;
      }
    }
    for (final v in _spriteEffects) {
      if (v.active) {
        v.life -= dt;
        if (v.life <= 0) v.active = false;
      }
    }

    final p = game.player!;
    if (!p.hasUpgrade(RunUpgrade.labLightning)) return;
    _lightningTimer -= dt;
    if (_lightningTimer > 0) return;

    const maxRangeSq = 420.0 * 420.0;
    double bestDistSq = maxRangeSq;
    double? tx, ty;
    dynamic primaryTarget;
    for (final e in game.enemies) {
      if (!e.isMounted || e.isDead || e.isVanishing) continue;
      final dx = e.position.x - p.position.x;
      final dy = e.position.y - p.position.y;
      final dSq = dx * dx + dy * dy;
      if (dSq < bestDistSq) {
        bestDistSq = dSq;
        tx = e.position.x;
        ty = e.position.y;
        primaryTarget = e;
      }
    }
    final b = game.boss;
    if (b != null && b.isMounted && !b.isDead) {
      final dx = b.position.x - p.position.x;
      final dy = b.position.y - p.position.y;
      final dSq = dx * dx + dy * dy;
      if (dSq < bestDistSq) {
        tx = b.position.x;
        ty = b.position.y;
        primaryTarget = b;
      }
    }
    if (primaryTarget == null || tx == null || ty == null) {
      _lightningTimer = 0.25;
      return;
    }

    _lightningTimer = 3.0;
    final primaryDamage = 28.0 * p.damageMultiplier;
    final chainDamage = primaryDamage * 0.5; // Sát thương lan giảm còn 50%

    // Đánh mục tiêu đầu tiên (100% ST)
    if (primaryTarget == b) {
      b!.takeDamage(primaryDamage);
    } else {
      _push.setValues(tx - p.position.x, ty - p.position.y);
      primaryTarget.takeDamage(primaryDamage, _push, knockbackDistance: 4.0);
    }
    _spawnBolt(p.position.x, p.position.y - 12, tx, ty, isPrimary: true);
    _spawnSpriteVfx(tx, ty - 14, size: 108, duration: 0.36, isNova: false);
    AudioSettingsService.instance.playLightning();

    // Tìm tối đa 5 mục tiêu gần nhất quanh mục tiêu đầu tiên để sét đánh lan
    const chainRangeSq = 185.0 * 185.0;
    final candidates = <(double distSq, dynamic target, double x, double y)>[];
    for (final e in game.enemies) {
      if (identical(e, primaryTarget) || !e.isMounted || e.isDead || e.isVanishing) {
        continue;
      }
      final dx = e.position.x - tx;
      final dy = e.position.y - ty;
      final dSq = dx * dx + dy * dy;
      if (dSq <= chainRangeSq) {
        candidates.add((dSq, e, e.position.x, e.position.y));
      }
    }
    if (b != null && !identical(b, primaryTarget) && b.isMounted && !b.isDead) {
      final dx = b.position.x - tx;
      final dy = b.position.y - ty;
      final dSq = dx * dx + dy * dy;
      if (dSq <= chainRangeSq) {
        candidates.add((dSq, b, b.position.x, b.position.y));
      }
    }
    candidates.sort((a, c) => a.$1.compareTo(c.$1));

    final chainLimit = math.min(5, candidates.length);
    for (var i = 0; i < chainLimit; i++) {
      final item = candidates[i];
      final target = item.$2;
      final cx = item.$3;
      final cy = item.$4;
      if (target == b) {
        if (b == null || b.isDead || !b.isMounted) continue;
        b.takeDamage(chainDamage);
      } else {
        if (target.isDead || target.isVanishing || !target.isMounted) continue;
        _push.setValues(cx - tx, cy - ty);
        target.takeDamage(chainDamage, _push, knockbackDistance: 2.0);
      }
      _spawnBolt(tx, ty, cx, cy, isPrimary: false);
      _spawnSpriteVfx(cx, cy - 10, size: 76, duration: 0.32, isNova: false);
    }
  }

  /// Hiệu ứng xuất hiện Boss hoành tráng: sét đánh lớn + vụ nổ triệu hồi + 4 tia sét vòng ngoài
  void spawnBossEntranceVfx(double x, double y) {
    _spawnSpriteVfx(x, y - 16, size: 175, duration: 0.48, isNova: false);
    _spawnSpriteVfx(x, y, size: 168, duration: 0.44, isNova: true);
    for (int i = 0; i < 4; i++) {
      final a = i * (math.pi * 0.5) + math.pi * 0.25;
      final ox = x + math.cos(a) * 68.0;
      final oy = y + math.sin(a) * 68.0;
      _spawnBolt(x, y - 40, ox, oy, isPrimary: true);
      _spawnSpriteVfx(ox, oy - 10, size: 88, duration: 0.34, isNova: false);
    }
    AudioSettingsService.instance.playLightning();
    AudioSettingsService.instance.playExplosion();
  }

  /// Nổ bài tập nhóm: xếp hàng xử lý tuần tự (không đệ quy) để tránh RangeError khi nổ dây chuyền
  void triggerNovaBurst(double x, double y) {
    final p = game.player;
    if (p == null || !p.hasUpgrade(RunUpgrade.novaBurst)) return;
    if (_pendingNovas.length < 16) {
      _pendingNovas.add((x, y));
    }
    if (_drainingNovas) return;
    _drainingNovas = true;
    try {
      var processed = 0;
      while (_pendingNovas.isNotEmpty && processed < 16) {
        final next = _pendingNovas.removeAt(0);
        processed++;
        final curPlayer = game.player;
        if (curPlayer == null || game.isGameOver || game.isVictory) break;
        _damageCircle(next.$1, next.$2, 62.0, 14.0 * curPlayer.damageMultiplier);
        _spawnSpriteVfx(next.$1, next.$2, size: 112, duration: 0.34, isNova: true);
        AudioSettingsService.instance.playExplosion();
      }
    } finally {
      _pendingNovas.clear();
      _drainingNovas = false;
    }
  }

  @override
  void update(double dt) {
    if (game.isGameOver ||
        game.isVictory ||
        game.isChoosingUpgrade ||
        game.isPausedByUi ||
        game.player?.isMounted != true) {
      return;
    }
    final p = game.player!;
    if (!game.isBossCinematicActive) {
      _updateOrbit(dt);
      _updateLabLightning(dt);
    }
    for (var i = 0; i < capacity; i++) {
      final f = _fields[i];
      if (!f.active) continue;
      var step = dt;
      if (f.warning > 0) {
        step = math.max(0, dt - f.warning);
        f.warning = math.max(0, f.warning - dt);
        if (f.warning > 0) continue;
        f.fill.color = GameConstants.hudDangerColor.withValues(alpha: 0.3);
        f.stroke.strokeWidth = f.kind == _FieldKind.shockwave ? 6 : 3;
        // Khi vùng cảnh báo kỹ năng Boss vừa kích nổ -> bật hiệu ứng sprite-sheet AI sét/nổ cực lực!
        switch (f.kind) {
          case _FieldKind.blast:
            _spawnSpriteVfx(
              f.x,
              f.y,
              size: math.max(118.0, f.radius * 2.3),
              duration: 0.36,
              isNova: true,
            );
            AudioSettingsService.instance.playExplosion();
            game.triggerScreenShake(intensity: 5.5, duration: 0.16);
            break;
          case _FieldKind.shockwave:
            _spawnSpriteVfx(f.x, f.y, size: 195.0, duration: 0.44, isNova: true);
            for (int k = 0; k < 4; k++) {
              final a = k * (math.pi * 0.5);
              _spawnSpriteVfx(
                f.x + math.cos(a) * 86.0,
                f.y + math.sin(a) * 86.0 - 10.0,
                size: 105.0,
                duration: 0.36,
                isNova: false,
              );
            }
            AudioSettingsService.instance.playExplosion();
            AudioSettingsService.instance.playLightning();
            game.triggerScreenShake(intensity: 8.5, duration: 0.24);
            break;
          case _FieldKind.fire:
            _spawnSpriteVfx(f.x, f.y, size: 118.0, duration: 0.36, isNova: true);
            AudioSettingsService.instance.playExplosion();
            break;
          case _FieldKind.lane:
            _spawnBolt(f.x, f.y, f.endX, f.endY, isPrimary: true);
            for (int k = 1; k <= 4; k++) {
              final frac = k / 4.0;
              final lx = f.x + (f.endX - f.x) * frac;
              final ly = f.y + (f.endY - f.y) * frac;
              _spawnSpriteVfx(
                lx,
                ly - 10.0,
                size: 92.0,
                duration: 0.32,
                isNova: false,
              );
            }
            AudioSettingsService.instance.playLightning();
            game.triggerScreenShake(intensity: 5.0, duration: 0.15);
            break;
          default:
            break;
        }
      }
      final oldLife = f.life;
      f.life -= step;
      f.tick -= step;
      if (f.kind == _FieldKind.shield) {
        f.x = p.position.x;
        f.y = p.position.y;
        bool absorbed = false;
        for (var j = game.activeBullets.length - 1; j >= 0; j--) {
          final b = game.activeBullets[j];
          if (!b.isEnemyBullet || b.isConsumed) continue;
          final dx = b.position.x - f.x, dy = b.position.y - f.y;
          final r = f.radius + b.size.x * 0.5;
          if (dx * dx + dy * dy <= r * r) {
            b.consume();
            absorbed = true;
          }
        }
        if (absorbed && f.tick <= 0) {
          f.tick = 0.75;
          _damageCircle(f.x, f.y, 105, f.damage * p.damageMultiplier);
          game.spawnHitParticles(
            x: f.x,
            y: f.y,
            color: GameConstants.pixelGold,
            count: 4,
          );
        }
      } else if (f.kind == _FieldKind.turret && f.tick <= 0) {
        f.tick = 0.6;
        _turretFire(f);
      } else if (f.kind == _FieldKind.healing && f.tick <= 0) {
        f.tick = 0.6;
        final dx = p.position.x - f.x, dy = p.position.y - f.y;
        if (dx * dx + dy * dy <= f.radius * f.radius) p.heal(2);
        _damageCircle(
          f.x,
          f.y,
          f.radius,
          f.damage * p.damageMultiplier,
          slow: true,
        );
      } else if (i > 0) {
        final dx = p.position.x - f.x, dy = p.position.y - f.y;
        final distanceSq = dx * dx + dy * dy;
        bool hit = false;
        if (f.kind == _FieldKind.lane) {
          hit = segmentHitsCircle(
            f.x,
            f.y,
            f.endX,
            f.endY,
            p.position.x,
            p.position.y,
            f.radius + 15,
          );
        } else if (f.kind == _FieldKind.shockwave) {
          final distance = math.sqrt(distanceSq);
          final oldRadius =
              (1 - oldLife / f.duration).clamp(0.0, 1.0) * f.radius;
          final newRadius =
              (1 - f.life / f.duration).clamp(0.0, 1.0) * f.radius;
          hit = distance >= oldRadius - 22 && distance <= newRadius + 22;
        } else {
          hit = distanceSq <= (f.radius + 15) * (f.radius + 15);
        }
        if (hit && f.tick <= 0 && (!f.hitPlayer || f.kind == _FieldKind.fire)) {
          p.takeDamage(f.damage);
          f.hitPlayer = true;
          f.tick = 0.65;
        }
      }
      if (f.life <= 0) f.active = false;
    }
  }

  static bool segmentHitsCircle(
    double ax,
    double ay,
    double bx,
    double by,
    double x,
    double y,
    double radius,
  ) {
    final dx = bx - ax, dy = by - ay;
    final length = dx * dx + dy * dy;
    final t = length == 0
        ? 0.0
        : (((x - ax) * dx + (y - ay) * dy) / length).clamp(0.0, 1.0);
    final ex = x - ax - t * dx, ey = y - ay - t * dy;
    return ex * ex + ey * ey <= radius * radius;
  }

  @override
  void render(Canvas canvas) {
    for (var i = 0; i < capacity; i++) {
      final f = _fields[i];
      if (!f.active) continue;
      final center = Offset(f.x, f.y);
      if (f.kind == _FieldKind.lane) {
        final dx = f.endX - f.x, dy = f.endY - f.y;
        canvas.save();
        canvas.translate(f.x, f.y);
        canvas.rotate(math.atan2(dy, dx));
        final rect = Rect.fromLTWH(
          0,
          -f.radius,
          math.sqrt(dx * dx + dy * dy),
          f.radius * 2,
        );
        canvas.drawRect(rect, f.fill);
        canvas.drawRect(rect, f.stroke);
        canvas.restore();
      } else {
        if (!game.isVisibleInCamera(f.x, f.y, f.radius + 30, f.radius + 30)) {
          continue;
        }
        final radius = f.kind == _FieldKind.shockwave && f.warning <= 0
            ? (1 - f.life / f.duration).clamp(0.0, 1.0) * f.radius
            : f.radius;
        if (f.kind != _FieldKind.shockwave || f.warning > 0) {
          canvas.drawCircle(center, radius, f.fill);
        }
        canvas.drawCircle(center, radius, f.stroke);
        if (f.warning > 0) {
          canvas.drawCircle(
            center,
            f.radius * (1 - (f.warning / 0.9).clamp(0.0, 1.0)),
            f.stroke,
          );
          canvas.drawLine(
            Offset(f.x - 7, f.y - 7),
            Offset(f.x + 7, f.y + 7),
            f.stroke,
          );
          canvas.drawLine(
            Offset(f.x - 7, f.y + 7),
            Offset(f.x + 7, f.y - 7),
            f.stroke,
          );
        }
      }
      if (f.kind == _FieldKind.turret) {
        f.spritePosition.setValues(f.x - 19, f.y - 19);
        _laptop?.render(
          canvas,
          position: f.spritePosition,
          size: _turretSize,
          overridePaint: _spritePaint,
        );
      }
    }
    final p = game.player;
    if (p != null && !game.isGameOver && p.hasUpgrade(RunUpgrade.orbit)) {
      for (var i = 0; i < 3; i++) {
        final point = _bookPositions[i];
        canvas.save();
        canvas.translate(point.x - 19.2, point.y - 19.2);
        _book?.render(canvas, size: _bookSize, overridePaint: _spritePaint);
        canvas.restore();
      }
    }
    // Vẽ tia sét chính & tia sét lan răng cưa
    for (final s in _boltSegments) {
      if (!s.active) continue;
      final dx = s.x2 - s.x1;
      final dy = s.y2 - s.y1;
      final len = math.sqrt(dx * dx + dy * dy).clamp(1.0, 1000.0);
      final nx = -dy / len;
      final ny = dx / len;
      final jitter = s.isPrimary ? 13.0 : 9.0;
      final p1x = s.x1 + dx * 0.33 + nx * jitter;
      final p1y = s.y1 + dy * 0.33 + ny * jitter;
      final p2x = s.x1 + dx * 0.67 - nx * jitter;
      final p2y = s.y1 + dy * 0.67 - ny * jitter;
      final path = Path()
        ..moveTo(s.x1, s.y1)
        ..lineTo(p1x, p1y)
        ..lineTo(p2x, p2y)
        ..lineTo(s.x2, s.y2);
      canvas.drawPath(path, _lightningGlowPaint);
      canvas.drawPath(
        path,
        s.isPrimary ? _lightningPaint : _lightningChainPaint,
      );
      canvas.drawPath(path, _lightningCorePaint);
    }
    // Vẽ hiệu ứng pixel 4 frame cho Sét đánh & Vụ nổ
    for (final v in _spriteEffects) {
      if (!v.active) continue;
      final frames = v.isNova ? _novaFrames : _lightningFrames;
      final progress = (1.0 - v.life / v.duration).clamp(0.0, 0.999);
      if (frames.isNotEmpty) {
        final idx = (progress * frames.length).floor().clamp(
          0,
          frames.length - 1,
        );
        final half = v.size * 0.5;
        _vfxPos.setValues(v.x - half, v.y - half);
        _vfxSize.setValues(v.size, v.size);
        frames[idx].render(
          canvas,
          position: _vfxPos,
          size: _vfxSize,
          overridePaint: _spritePaint,
        );
      } else if (v.isNova) {
        _novaPaint.color = GameConstants.pixelOrange.withValues(
          alpha: (1.0 - progress) * 0.9,
        );
        canvas.drawCircle(
          Offset(v.x, v.y),
          14.0 + 48.0 * progress,
          _novaPaint,
        );
      }
    }
  }
}
