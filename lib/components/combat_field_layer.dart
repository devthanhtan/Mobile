import 'dart:math' as math;

import 'package:flame/components.dart';
import 'package:flutter/material.dart';

import '../constants.dart';
import '../game/huit_game.dart';
import '../models/player_class.dart';
import '../models/run_features.dart';
import '../models/weapon_config.dart';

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

/// Một lớp cố định cho kỹ năng, sách hộ vệ và cảnh báo boss.
/// Slot 0 dành cho người chơi; 9 slot còn lại cho boss. Không sinh component
/// theo nhịp đòn đánh, không quét world.children, không nạp ảnh trong update.
class CombatFieldLayer extends PositionComponent
    with HasGameReference<HuitDeadlineGame> {
  static const capacity = 10;
  final _fields = List.generate(capacity, (_) => _Field());
  final _push = Vector2.zero();
  final _bookPositions = [Vector2.zero(), Vector2.zero()];
  final _bookSize = Vector2.all(24);
  final _turretSize = Vector2.all(38);
  final Paint _spritePaint = Paint()..filterQuality = FilterQuality.none;
  Sprite? _book;
  Sprite? _laptop;
  double _orbitPhase = 0, _orbitTick = 0;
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
      return _spawn(
        _FieldKind.turret,
        x,
        y,
        28,
        0,
        skill.duration,
        16,
        player: true,
      );
    }
    final food = skill == ClassSkill.food;
    return _spawn(
      food ? _FieldKind.healing : _FieldKind.shield,
      p.position.x,
      p.position.y,
      food ? 90 : 55,
      0,
      skill.duration,
      food ? 6 : 12,
      player: true,
    );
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
    final enemies = game.enemies;
    for (var i = enemies.length - 1; i >= 0; i--) {
      final e = enemies[i];
      if (!e.isMounted || e.isDead || e.isVanishing) continue;
      final dx = e.position.x - x, dy = e.position.y - y;
      final r = radius + e.size.x * 0.4;
      if (dx * dx + dy * dy > r * r) continue;
      _push.setValues(dx, dy);
      e.takeDamage(damage, _push, knockbackDistance: 2);
      if (slow) e.slowFor(0.7);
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
    _orbitPhase = (_orbitPhase + dt * 2.5) % (math.pi * 2);
    final count = p.hasStudyCircle ? 2 : 1;
    for (var i = 0; i < count; i++) {
      final angle = _orbitPhase + i * math.pi;
      _bookPositions[i].setValues(
        p.position.x + math.cos(angle) * 64,
        p.position.y + math.sin(angle) * 64,
      );
    }
    _orbitTick -= dt;
    if (_orbitTick > 0) return;
    _orbitTick = 0.6;
    for (var i = 0; i < count; i++) {
      final point = _bookPositions[i];
      _damageCircle(point.x, point.y, 14, 12 * p.damageMultiplier);
    }
    if (p.hasStudyCircle) p.restoreBrainpower(1);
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
    _updateOrbit(dt);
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
      for (var i = 0; i < (p.hasStudyCircle ? 2 : 1); i++) {
        final point = _bookPositions[i];
        canvas.save();
        canvas.translate(point.x - 12, point.y - 12);
        _book?.render(canvas, size: _bookSize, overridePaint: _spritePaint);
        canvas.restore();
      }
    }
  }
}
