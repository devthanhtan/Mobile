import 'dart:math' as math;

import 'package:flame/components.dart';
import 'package:flutter/material.dart';

import '../game/huit_game.dart';
import '../models/run_features.dart';

/// Hình học cố định, không thêm hitbox hoặc quét cây component.
class ArenaMechanics extends PositionComponent
    with HasGameReference<HuitDeadlineGame> {
  final String stageId;
  late final List<Rect> obstacles, zones, _shadows, _planks;
  double clock = 0, _hurtCooldown = 0;
  static const volunteerCenter = Offset(640, 490);
  final _wood = Paint()..color = const Color(0xFF634B36);
  final _top = Paint()..color = const Color(0xFFA57B4E);
  final _shadow = Paint()..color = const Color(0x66000000);
  final _line = Paint()
    ..color = const Color(0xFFD5B47C)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 2;
  final _wet = Paint()..color = const Color(0x5540C4FF);
  final _warn = Paint()
    ..color = const Color(0x88FFCE54)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 2;
  final _laser = Paint()..color = const Color(0xAADD3355);
  final _circle = Paint()
    ..color = const Color(0xAAFFD54F)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 3;
  ArenaMechanics(this.stageId) : super(priority: 4) {
    obstacles = switch (stageId) {
      'exam_hall' => const [
        Rect.fromLTWH(325, 405, 140, 52),
        Rect.fromLTWH(815, 405, 140, 52),
        Rect.fromLTWH(325, 825, 140, 52),
        Rect.fromLTWH(815, 825, 140, 52),
      ],
      'library' => const [
        Rect.fromLTWH(348, 350, 48, 180),
        Rect.fromLTWH(884, 350, 48, 180),
        Rect.fromLTWH(348, 750, 48, 180),
        Rect.fromLTWH(884, 750, 48, 180),
      ],
      _ => const [],
    };
    zones = switch (stageId) {
      'lab' => const [
        Rect.fromLTWH(244, 465, 792, 24),
        Rect.fromLTWH(778, 300, 24, 680),
      ],
      'canteen' => const [
        Rect.fromLTWH(330, 380, 160, 130),
        Rect.fromLTWH(790, 730, 160, 130),
        Rect.fromLTWH(540, 890, 200, 100),
      ],
      _ => const [],
    };
    _shadows = [for (final r in obstacles) r.shift(const Offset(5, 6))];
    _planks = [for (final r in obstacles) r.deflate(5)];
  }
  Map<String, dynamic> checkpoint() => {
    'clock': clock,
    'hurtCd': _hurtCooldown,
  };
  void restoreCheckpoint(Map<String, dynamic> data) {
    clock = data.number('clock');
    _hurtCooldown = data.number('hurtCd');
  }

  String get hint => switch (stageId) {
    'exam_hall' => 'Bàn học chặn người và đạn • tận dụng để núp',
    'library' => 'Kệ sách tạo lối hẹp • giữ đường rút lui',
    'lab' => 'Laser vàng cảnh báo trước khi chuyển đỏ',
    _ => 'Sàn ướt làm trượt chân • Dash để thoát nhanh',
  };
  bool isBlocked(double x, double y, [double radius = 16]) {
    for (final r in obstacles) {
      if (x > r.left - radius &&
          x < r.right + radius &&
          y > r.top - radius &&
          y < r.bottom + radius) {
        return true;
      }
    }
    return false;
  }

  bool slipperyAt(double x, double y) {
    if (stageId != 'canteen') return false;
    for (final r in zones) {
      if (x >= r.left && x <= r.right && y >= r.top && y <= r.bottom) {
        return true;
      }
    }
    return false;
  }

  void resolve(
    PositionComponent actor,
    double oldX,
    double oldY,
    double radius,
  ) {
    for (final r in obstacles) {
      final l = r.left - radius,
          rr = r.right + radius,
          t = r.top - radius,
          b = r.bottom + radius;
      var x = actor.position.x, y = actor.position.y;
      if (x <= l || x >= rr || y <= t || y >= b) continue;
      if (oldX > l && oldX < rr && oldY > t && oldY < b) {
        final a = (x - l).abs(),
            c = (x - rr).abs(),
            d = (y - t).abs(),
            e = (y - b).abs();
        final nearest = math.min(math.min(a, c), math.min(d, e));
        if (nearest == a) {
          x = l;
        } else if (nearest == c) {
          x = rr;
        } else if (nearest == d) {
          y = t;
        } else {
          y = b;
        }
      } else if (oldX <= l || oldX >= rr) {
        x = oldX;
      } else {
        y = oldY;
      }
      actor.position.setValues(x, y);
    }
  }

  double clipRay(
    double x,
    double y,
    double dx,
    double dy,
    double distance, [
    double radius = 0,
  ]) {
    var nearest = distance;
    for (final r in obstacles) {
      var lo = 0.0, hi = nearest;
      final l = r.left - radius,
          rr = r.right + radius,
          t = r.top - radius,
          b = r.bottom + radius;
      if (dx.abs() < .00001) {
        if (x < l || x > rr) continue;
      } else {
        final a = (l - x) / dx, c = (rr - x) / dx;
        lo = math.max(lo, math.min(a, c));
        hi = math.min(hi, math.max(a, c));
      }
      if (dy.abs() < .00001) {
        if (y < t || y > b) continue;
      } else {
        final a = (t - y) / dy, c = (b - y) / dy;
        lo = math.max(lo, math.min(a, c));
        hi = math.min(hi, math.max(a, c));
      }
      if (lo <= hi && hi >= 0) nearest = math.min(nearest, lo);
    }
    return nearest;
  }

  bool blocksShot(
    double ax,
    double ay,
    double bx,
    double by, [
    double radius = 0,
  ]) {
    if (obstacles.isEmpty) return false;
    final dx = bx - ax, dy = by - ay, len = math.sqrt(dx * dx + dy * dy);
    return len > .0001 &&
        clipRay(ax, ay, dx / len, dy / len, len, radius) < len - .0001;
  }

  @override
  void update(double dt) {
    super.update(dt);
    if (game.isGameOver ||
        game.isVictory ||
        game.isAwaitingReturnPortal ||
        game.isBossCinematicActive) {
      return;
    }
    clock += dt;
    _hurtCooldown = math.max(0, _hurtCooldown - dt);
    final p = game.player;
    if (stageId != 'lab' ||
        clock % 6 < 4.8 ||
        clock % 6 >= 5.8 ||
        p == null ||
        _hurtCooldown > 0) {
      return;
    }
    for (final r in zones) {
      if (p.position.x >= r.left - 14 &&
          p.position.x <= r.right + 14 &&
          p.position.y >= r.top - 14 &&
          p.position.y <= r.bottom + 14) {
        p.takeDamage(8);
        _hurtCooldown = .8;
        break;
      }
    }
  }

  @override
  void render(Canvas canvas) {
    for (var i = 0; i < obstacles.length; i++) {
      canvas.drawRect(_shadows[i], _shadow);
      canvas.drawRect(obstacles[i], _wood);
      canvas.drawRect(_planks[i], _top);
      canvas.drawRect(obstacles[i], _line);
    }
    if (stageId == 'canteen') {
      for (final r in zones) {
        canvas.drawOval(r, _wet);
      }
    }
    if (stageId == 'lab' &&
        !game.isAwaitingReturnPortal &&
        clock % 6 >= 3.8 &&
        clock % 6 < 5.8) {
      for (final r in zones) {
        canvas.drawRect(r, clock % 6 >= 4.8 ? _laser : _warn);
      }
    }
    if (game.activeEvent == RunEvent.volunteer) {
      canvas.drawCircle(volunteerCenter, 90, _circle);
    }
  }
}
