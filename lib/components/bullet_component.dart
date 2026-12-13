import 'dart:async';
import 'dart:math' as math;

import 'package:flame/collisions.dart';
import 'package:flame/components.dart';
import 'package:flutter/material.dart';

import '../constants.dart';
import '../game/huit_game.dart';
import '../models/weapon_config.dart';
import '../models/run_features.dart';
import 'enemy_component.dart';

/// Đạn bắn tái sử dụng qua Object Pool hỗ trợ hoạt ảnh và cơ chế riêng cho từng vũ khí:
/// - Bút bi (penInk): đạn mực 3 frame + vệt xanh ngắn phía sau.
/// - USB (usbShuriken): xoay 4 frame 90 độ, nảy tường đấu trường tối đa 2 lần, gây sát thương mỗi lần nảy.
/// - Trà sữa (bobaPearl): đạn trân châu nảy nhẹ, trúng quái hồi máu nhỏ cho người chơi + nổ bong bóng.
/// - Đạn quái/Boss (standard): lõi sáng + viền cảnh báo rõ nét.
/// Mọi Paint đều tái sử dụng, không quét world.children, không tạo object mới trong update/render.
class BulletComponent extends PositionComponent
    with CollisionCallbacks, HasGameReference<HuitDeadlineGame> {
  final Vector2 direction = Vector2(1, 0);
  double speed;
  double damage;
  Color color;
  Color secondaryColor;
  double maxDistance;
  bool isEnemyBullet;
  BulletVisualStyle visualStyle;
  int remainingBounces;
  int remainingPierces;
  bool slowOnHit, seekOnBounce;
  double healOnHit;
  bool bubbleOnHit;
  double knockback;

  double _traveledDistance = 0;
  double _animTime = 0;
  bool _hasHit = false;
  bool inPool = false;
  EnemyComponent? _lastHitEnemy;
  bool _hasLaunchSegment = false;
  double _launchX = 0;
  double _launchY = 0;

  /// Đạn hiện ở đầu nòng nhưng lần quét đầu vẫn bắt được quái đang áp sát thân.
  void startCollisionAt(double x, double y) {
    _launchX = x;
    _launchY = y;
    _hasLaunchSegment = true;
  }

  CircleHitbox? _hitbox;

  // Toàn bộ Paint tái sử dụng, không cấp phát trong render()
  final Paint _outerGlowPaint = Paint();
  final Paint _bodyPaint = Paint();
  final Paint _corePaint = Paint();
  final Paint _trailPaint = Paint()..style = PaintingStyle.stroke;
  static final Paint _outlinePaint = Paint()
    ..color = GameConstants.pixelInk
    ..style = PaintingStyle.fill;

  BulletComponent({
    required super.position,
    required Vector2 direction,
    required this.damage,
    this.speed = GameConstants.bulletSpeed,
    this.color = GameConstants.pixelCyan,
    this.secondaryColor = GameConstants.pixelHuitBlue,
    this.maxDistance = GameConstants.bulletMaxDistance,
    this.isEnemyBullet = false,
    double bulletRadius = 8.0,
    this.visualStyle = BulletVisualStyle.standard,
    this.remainingBounces = 0,
    this.remainingPierces = 0,
    this.slowOnHit = false,
    this.seekOnBounce = false,
    this.healOnHit = 0.0,
    this.bubbleOnHit = false,
    this.knockback = 7.0,
  }) : super(
         size: Vector2.all(bulletRadius * 2),
         anchor: Anchor.center,
         priority: isEnemyBullet ? 15 : 14,
       ) {
    if (direction.length2 > 0) {
      this.direction.setFrom(direction);
      this.direction.normalize();
    }
    _syncPaints();
  }

  bool get isConsumed => _hasHit;

  // Người chơi dùng swept-check; đạn quái chỉ cần gặp hitbox active của người chơi.
  CollisionType get _collisionType =>
      isEnemyBullet ? CollisionType.passive : CollisionType.inactive;

  void _syncPaints() {
    _outerGlowPaint.color = color.withValues(alpha: 0.34);
    _bodyPaint.color = color;
    _corePaint.color = isEnemyBullet
        ? const Color(0xFFFFEBEE)
        : GameConstants.pixelWhite;
    _trailPaint
      ..color = secondaryColor.withValues(alpha: 0.78)
      ..strokeWidth = 3.2
      ..strokeCap = StrokeCap.square;
  }

  /// Thiết lập lại toàn bộ trạng thái khi lấy đạn ra từ Object Pool
  void reset({
    required double x,
    required double y,
    required double dirX,
    required double dirY,
    required double damage,
    required double speed,
    required Color color,
    required double maxDistance,
    required bool isEnemyBullet,
    double bulletRadius = 8.0,
    BulletVisualStyle visualStyle = BulletVisualStyle.standard,
    int remainingBounces = 0,
    int remainingPierces = 0,
    bool slowOnHit = false,
    bool seekOnBounce = false,
    double healOnHit = 0.0,
    bool bubbleOnHit = false,
    double knockback = 7.0,
    Color secondaryColor = GameConstants.pixelHuitBlue,
  }) {
    position.setValues(x, y);
    direction.setValues(dirX, dirY);
    if (direction.length2 > 0.000001) {
      direction.normalize();
    } else {
      direction.setValues(1, 0);
    }
    this.damage = damage;
    this.speed = speed;
    this.color = color;
    this.secondaryColor = secondaryColor;
    this.maxDistance = maxDistance;
    this.isEnemyBullet = isEnemyBullet;
    this.visualStyle = visualStyle;
    this.remainingBounces = remainingBounces;
    this.remainingPierces = remainingPierces;
    this.slowOnHit = slowOnHit;
    this.seekOnBounce = seekOnBounce;
    this.healOnHit = healOnHit;
    this.bubbleOnHit = bubbleOnHit;
    this.knockback = knockback;
    priority = isEnemyBullet ? 15 : 14;

    final diameter = bulletRadius * 2;
    size.setValues(diameter, diameter);
    if (_hitbox != null) {
      _hitbox!.radius = diameter * 0.45;
      _hitbox!.position.setValues(bulletRadius, bulletRadius);
      _hitbox!.collisionType = _collisionType;
    }

    _traveledDistance = 0;
    _animTime = 0;
    _hasHit = false;
    _lastHitEnemy = null;
    _hasLaunchSegment = false;
    inPool = false;
    _syncPaints();
  }

  Map<String, dynamic>? checkpoint(List<EnemyComponent> enemies) =>
      _hasHit || inPool
      ? null
      : {
          'x': x,
          'y': y,
          'dx': direction.x,
          'dy': direction.y,
          'damage': damage,
          'speed': speed,
          'color': color.toARGB32(),
          'secondary': secondaryColor.toARGB32(),
          'range': maxDistance,
          'enemy': isEnemyBullet,
          'radius': size.x * .5,
          'style': visualStyle.name,
          'bounces': remainingBounces,
          'pierces': remainingPierces,
          'slow': slowOnHit,
          'seek': seekOnBounce,
          'heal': healOnHit,
          'bubble': bubbleOnHit,
          'knockback': knockback,
          'traveled': _traveledDistance,
          'anim': _animTime,
          'lastEnemy': _lastHitEnemy == null
              ? -1
              : enemies.indexOf(_lastHitEnemy!),
          'launch': _hasLaunchSegment,
          'launchX': _launchX,
          'launchY': _launchY,
        };
  void restoreCheckpoint(Map<String, dynamic> d, List<EnemyComponent> enemies) {
    _traveledDistance = d.number('traveled');
    _animTime = d.number('anim');
    final index = d.number('lastEnemy', -1).toInt();
    _lastHitEnemy = index >= 0 && index < enemies.length
        ? enemies[index]
        : null;
    _hasLaunchSegment = d['launch'] == true;
    _launchX = d.number('launchX');
    _launchY = d.number('launchY');
  }

  void consume() {
    if (_hasHit) {
      return;
    }
    _hasHit = true;
    _hitbox?.collisionType = CollisionType.inactive;
    removeFromParent();
  }

  /// Xử lý trúng mục tiêu (hồi máu + nổ bong bóng làm chậm trà sữa, xuyên tia điện bút bi, hoặc nảy truy đuổi USB)
  void applyHitFeedbackAndConsumeOrBounce({
    required double hitX,
    required double hitY,
    EnemyComponent? hitEnemy,
  }) {
    if (slowOnHit && hitEnemy != null) {
      hitEnemy.slowFor(1.5);
    }
    if (healOnHit > 0) {
      final p = game.player;
      if (p != null) {
        final before = p.currentHp;
        p.healFromProjectile(healOnHit);
        if (p.currentHp > before) {
          game.spawnHitParticles(
            x: p.position.x,
            y: p.position.y - 8,
            color: GameConstants.pixelEmerald,
            count: 3,
            speed: 55.0,
            size: 4.5,
            life: 0.35,
            isBubble: true,
          );
        }
      }
    }
    if (bubbleOnHit) {
      // Nổ bong bóng trà sữa + sát thương lan nhẹ 42px quanh điểm vỡ
      game.spawnHitParticles(
        x: hitX,
        y: hitY,
        color: secondaryColor,
        count: 7,
        speed: 98.0,
        size: 6.0,
        life: 0.38,
        isBubble: true,
      );
      const splashRadiusSq = 42.0 * 42.0;
      final splashSnapshot = List<EnemyComponent>.of(game.enemies);
      for (final e in splashSnapshot) {
        if (e == hitEnemy || e.isDead || e.isVanishing || !e.isMounted) {
          continue;
        }
        final dx = e.position.x - hitX;
        final dy = e.position.y - hitY;
        if (dx * dx + dy * dy <= splashRadiusSq) {
          e.slowFor(1.2);
          e.takeDamage(6.0, direction, knockbackDistance: 4.0);
        }
      }
    }

    if (remainingPierces > 0 && hitEnemy != null) {
      remainingPierces--;
      position.setValues(hitX, hitY);
      _lastHitEnemy = hitEnemy;
      healOnHit = 0;
      // Tóe tia điện xanh cyan khi đạn Bút Bi xuyên qua mục tiêu
      game.spawnHitParticles(
        x: hitX,
        y: hitY,
        color: color,
        count: 4,
        speed: 135.0,
        size: 3.5,
        life: 0.22,
      );
      return;
    }
    // USB phi tiêu: nếu còn lượt nảy và vừa trúng quái, tự đổi hướng truy đuổi quái gần nhất
    if (remainingBounces > 0 && hitEnemy != null) {
      _attenuateBounce();
      _lastHitEnemy = hitEnemy;
      final nx = position.x - hitEnemy.position.x;
      final ny = position.y - hitEnemy.position.y;
      final nLenSq = nx * nx + ny * ny;
      if (nLenSq > 0.0001) {
        final invN = 1.0 / math.sqrt(nLenSq);
        final ux = nx * invN;
        final uy = ny * invN;
        final dot = direction.x * ux + direction.y * uy;
        direction.setValues(
          direction.x - 2.0 * dot * ux,
          direction.y - 2.0 * dot * uy,
        );
        direction.normalize();
      } else {
        direction.setValues(-direction.x, -direction.y);
      }
      if (seekOnBounce) {
        EnemyComponent? nearest;
        var best = 280.0 * 280.0;
        for (final e in game.enemies) {
          if (e == hitEnemy || e.isDead || e.isVanishing || !e.isMounted) {
            continue;
          }
          final dx = e.position.x - position.x, dy = e.position.y - position.y;
          final dist = dx * dx + dy * dy;
          if (dist < best &&
              !game.arena.blocksShot(
                position.x,
                position.y,
                e.position.x,
                e.position.y,
              )) {
            nearest = e;
            best = dist;
          }
        }
        if (nearest != null && best > .0001) {
          direction.setValues(
            (nearest.position.x - position.x) / math.sqrt(best),
            (nearest.position.y - position.y) / math.sqrt(best),
          );
        }
      }
      game.spawnHitParticles(
        x: hitX,
        y: hitY,
        color: color,
        count: 6,
        speed: 135.0,
        size: 4.0,
      );
      return;
    }

    consume();
  }

  void _attenuateBounce() {
    remainingBounces--;
    damage *= GameConstants.ricochetDamageRetention;
    healOnHit = 0;
  }

  @override
  FutureOr<void> onLoad() async {
    await super.onLoad();
    _hitbox = CircleHitbox(
      radius: size.x * 0.45,
      anchor: Anchor.center,
      position: Vector2(size.x * 0.5, size.y * 0.5),
    )..collisionType = _collisionType;
    add(_hitbox!);
  }

  @override
  void onMount() {
    super.onMount();
    game.registerBullet(this);
  }

  @override
  void onRemove() {
    game.unregisterBullet(this);
    super.onRemove();
    game.recycleBullet(this);
  }

  @override
  void renderTree(Canvas canvas) {
    final half = size.x * 0.85;
    if (!game.isVisibleInCamera(position.x, position.y, half, half)) {
      return;
    }
    super.renderTree(canvas);
  }

  @override
  void render(Canvas canvas) {
    final radius = size.x * 0.5;
    final center = Offset(radius, radius);

    switch (visualStyle) {
      case BulletVisualStyle.penInk:
        // Tia mực điện xanh cyan dài sắc nét (đạn xuyên tốc độ cao của SV CNTT)
        final frame = (_animTime * 22.0).floor() % 3;
        final tailLen = 18.0 + frame * 4.0;
        final tailEnd = Offset(
          center.dx - direction.x * tailLen,
          center.dy - direction.y * tailLen,
        );
        final tipEnd = Offset(
          center.dx + direction.x * (radius * 0.9),
          center.dy + direction.y * (radius * 0.9),
        );
        _trailPaint
          ..color = color.withValues(alpha: 0.45)
          ..strokeWidth = 7.5;
        canvas.drawLine(tailEnd, tipEnd, _trailPaint);
        _trailPaint
          ..color = color
          ..strokeWidth = 4.2;
        canvas.drawLine(tailEnd, tipEnd, _trailPaint);
        _trailPaint
          ..color = GameConstants.pixelWhite
          ..strokeWidth = 1.8;
        canvas.drawLine(center, tipEnd, _trailPaint);
        canvas.drawCircle(tipEnd, radius * 0.52, _corePaint);
        break;

      case BulletVisualStyle.usbShuriken:
        // USB phi tiêu vàng kim xoay tốc độ cao + vệt đuôi sáng vàng dài
        final tailEnd = Offset(
          center.dx - direction.x * 16.0,
          center.dy - direction.y * 16.0,
        );
        _trailPaint
          ..color = color.withValues(alpha: 0.52)
          ..strokeWidth = 4.5;
        canvas.drawLine(tailEnd, center, _trailPaint);
        final angle = _animTime * 22.0;
        final r = radius * 0.92;
        canvas.save();
        canvas.translate(center.dx, center.dy);
        canvas.rotate(angle);
        canvas.drawRect(
          Rect.fromCenter(
            center: Offset.zero,
            width: r * 2.0,
            height: r * 0.72,
          ),
          _outlinePaint,
        );
        canvas.drawRect(
          Rect.fromCenter(
            center: Offset.zero,
            width: r * 0.72,
            height: r * 2.0,
          ),
          _outlinePaint,
        );
        canvas.drawRect(
          Rect.fromCenter(
            center: Offset.zero,
            width: r * 1.72,
            height: r * 0.48,
          ),
          _bodyPaint,
        );
        canvas.drawRect(
          Rect.fromCenter(
            center: Offset.zero,
            width: r * 0.48,
            height: r * 1.72,
          ),
          _bodyPaint,
        );
        canvas.drawCircle(Offset.zero, r * 0.34, _corePaint);
        canvas.restore();
        break;

      case BulletVisualStyle.bobaPearl:
        // Hạt trân châu tròn to nảy nhẹ + hào quang xanh matcha + ánh kem bóng
        final bounceDy = math.sin(_animTime * 20.0) * 2.4;
        final pearlCenter = Offset(center.dx, center.dy + bounceDy);
        _outerGlowPaint.color = secondaryColor.withValues(alpha: 0.38);
        canvas.drawCircle(pearlCenter, radius * 1.08, _outerGlowPaint);
        canvas.drawCircle(pearlCenter, radius * 0.86, _outlinePaint);
        canvas.drawCircle(pearlCenter, radius * 0.72, _bodyPaint);
        canvas.drawCircle(
          Offset(
            pearlCenter.dx - radius * 0.24,
            pearlCenter.dy - radius * 0.24,
          ),
          radius * 0.26,
          _corePaint,
        );
        break;

      case BulletVisualStyle.standard:
        canvas.drawCircle(center, radius * 1.15, _outerGlowPaint);
        canvas.drawCircle(center, radius * 0.72, _bodyPaint);
        canvas.drawCircle(center, radius * 0.36, _corePaint);
        break;
    }
  }

  @override
  void update(double dt) {
    super.update(dt);
    if (_hasHit || game.isGameOver || game.isVictory) {
      return;
    }

    _animTime += dt;
    final prevX = position.x;
    final prevY = position.y;
    final stepDist = speed * dt;
    double nextX = prevX + direction.x * stepDist;
    double nextY = prevY + direction.y * stepDist;

    // USB Shuriken: nảy tường đấu trường tối đa 2 lần
    if (remainingBounces > 0) {
      const minWall = GameConstants.arenaPlayableMargin + 8.0;
      const maxWallX =
          GameConstants.arenaWidth - GameConstants.arenaPlayableMargin - 8.0;
      const maxWallY =
          GameConstants.arenaHeight - GameConstants.arenaPlayableMargin - 8.0;
      bool bouncedWall = false;

      if (nextX <= minWall && direction.x < 0) {
        nextX = minWall;
        direction.x = -direction.x;
        bouncedWall = true;
      } else if (nextX >= maxWallX && direction.x > 0) {
        nextX = maxWallX;
        direction.x = -direction.x;
        bouncedWall = true;
      }

      if (nextY <= minWall && direction.y < 0) {
        nextY = minWall;
        direction.y = -direction.y;
        bouncedWall = true;
      } else if (nextY >= maxWallY && direction.y > 0) {
        nextY = maxWallY;
        direction.y = -direction.y;
        bouncedWall = true;
      }

      if (bouncedWall) {
        _attenuateBounce();
        _lastHitEnemy = null;
        game.spawnHitParticles(
          x: nextX,
          y: nextY,
          color: color,
          count: 4,
          speed: 105.0,
          size: 3.5,
        );
      }
    }

    position.setValues(nextX, nextY);
    _traveledDistance += stepDist;

    final hitStartX = _hasLaunchSegment ? _launchX : prevX;
    final hitStartY = _hasLaunchSegment ? _launchY : prevY;
    _hasLaunchSegment = false;
    if (game.arena.blocksShot(
      hitStartX,
      hitStartY,
      nextX,
      nextY,
      size.x * .25,
    )) {
      consume();
      return;
    }
    // Vẫn chỉ một lần quét/frame, kể cả đoạn từ thân ra đầu nòng ở phát đầu.
    if (!isEnemyBullet &&
        _checkSweptPlayerHit(hitStartX, hitStartY, nextX, nextY)) {
      return;
    }

    if (_traveledDistance >= maxDistance ||
        nextX < -40 ||
        nextY < -40 ||
        nextX > GameConstants.arenaWidth + 40 ||
        nextY > GameConstants.arenaHeight + 40) {
      consume();
    }
  }

  /// Kiểm tra giao cắt đoạn thẳng AB với hình tròn mục tiêu (không sqrt, không tạo Vector2)
  bool _checkSweptPlayerHit(double ax, double ay, double bx, double by) {
    final bulletRadius = size.x * 0.45;
    final abx = bx - ax;
    final aby = by - ay;
    final abLenSq = abx * abx + aby * aby;

    final snapshot = List<EnemyComponent>.of(game.enemies);
    for (int i = snapshot.length - 1; i >= 0; i--) {
      final enemy = snapshot[i];
      if (enemy.isDead ||
          enemy.isVanishing ||
          !enemy.isMounted ||
          identical(enemy, _lastHitEnemy)) {
        continue;
      }
      final hitRadius = enemy.size.x * 0.45 + bulletRadius;
      if (_segmentHitsCircle(
        ax,
        ay,
        abx,
        aby,
        abLenSq,
        enemy.position.x,
        enemy.position.y,
        hitRadius,
      )) {
        enemy.takeDamage(damage, direction, knockbackDistance: knockback);
        applyHitFeedbackAndConsumeOrBounce(
          hitX: enemy.position.x,
          hitY: enemy.position.y,
          hitEnemy: enemy,
        );
        return true;
      }
    }

    final boss = game.boss;
    if (boss != null && boss.isMounted && !boss.isDead) {
      if (boss.hitConduitsAlongSegment(ax, ay, bx, by, damage, bulletRadius)) {
        consume();
        return true;
      }
      final bossRadius =
          (boss.size.x * GameConstants.bossHitboxRatio) * 0.5 + bulletRadius;
      if (_segmentHitsCircle(
        ax,
        ay,
        abx,
        aby,
        abLenSq,
        boss.position.x,
        boss.position.y,
        bossRadius,
      )) {
        boss.takeDamage(damage);
        applyHitFeedbackAndConsumeOrBounce(
          hitX: boss.position.x,
          hitY: boss.position.y,
        );
        return true;
      }
    }

    return false;
  }

  static bool _segmentHitsCircle(
    double ax,
    double ay,
    double abx,
    double aby,
    double abLenSq,
    double cx,
    double cy,
    double radius,
  ) {
    double closestX = ax;
    double closestY = ay;
    if (abLenSq > 0.000001) {
      double t = ((cx - ax) * abx + (cy - ay) * aby) / abLenSq;
      if (t < 0.0) {
        t = 0.0;
      } else if (t > 1.0) {
        t = 1.0;
      }
      closestX = ax + abx * t;
      closestY = ay + aby * t;
    }
    final dx = cx - closestX;
    final dy = cy - closestY;
    return (dx * dx + dy * dy) <= radius * radius;
  }
}
