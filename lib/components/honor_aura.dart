import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';

/// Huy chương, vòng nguyệt quế và tia sáng; dùng lại Paint/Path, không blur.
class HonorAuraArt {
  final _gold = Paint()..color = const Color(0xFFFFD45B);
  final _light = Paint()..color = const Color(0xFFFFF2B6);
  final _blue = Paint()..color = const Color(0xFF39BCEB);
  final _soft = Paint()..color = const Color(0x30FFD45B);
  final _stroke = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.6;
  static final _leaf = Path()
    ..moveTo(0, -7)
    ..quadraticBezierTo(8, -3, 0, 7)
    ..quadraticBezierTo(-4, 2, 0, -7);
  static final _spark = Path()
    ..moveTo(0, -1)
    ..lineTo(.35, -.35)
    ..lineTo(1, 0)
    ..lineTo(.35, .35)
    ..lineTo(0, 1)
    ..lineTo(-.35, .35)
    ..lineTo(-1, 0)
    ..lineTo(-.35, -.35)
    ..close();
  static final _ribbons = Path()
    ..moveTo(-7, -43)
    ..lineTo(-12, -59)
    ..lineTo(-3, -56)
    ..lineTo(0, -43)
    ..close()
    ..moveTo(7, -43)
    ..lineTo(12, -59)
    ..lineTo(3, -56)
    ..lineTo(0, -43)
    ..close();
  static final _laurels = _makeLaurels();
  static final _rays = _makeRays();
  static Path _makeLaurels() {
    final path = Path();
    for (final side in [-1, 1]) {
      for (var i = 0; i < 5; i++) {
        final angle = side * (.8 - i * .13),
            c = math.cos(angle) * .68,
            s = math.sin(angle) * .68;
        path.addPath(
          _leaf,
          Offset.zero,
          matrix4: Float64List.fromList([
            c,
            s,
            0,
            0,
            -s,
            c,
            0,
            0,
            0,
            0,
            1,
            0,
            side * (25 + i * .9),
            20 - i * 7,
            0,
            1,
          ]),
        );
      }
    }
    return path;
  }

  static Path _makeRays() {
    final path = Path();
    for (var i = 0; i < 10; i++) {
      final angle = i * math.pi / 5;
      path.moveTo(math.cos(angle) * 25, math.sin(angle) * 29);
      path.lineTo(math.cos(angle) * 39, math.sin(angle) * 44);
    }
    return path;
  }

  static final _star = _makeStar();
  static Path _makeStar() {
    final p = Path();
    for (var i = 0; i < 10; i++) {
      final a = -math.pi / 2 + i * math.pi / 5, r = i.isEven ? 6.0 : 2.8;
      final x = math.cos(a) * r, y = math.sin(a) * r;
      if (i == 0) {
        p.moveTo(x, y);
      } else {
        p.lineTo(x, y);
      }
    }
    return p..close();
  }

  void draw(Canvas canvas, Offset center, double bodySize, double time) {
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.scale(bodySize / 60);
    final pulse = .5 + .5 * math.sin(time * 2.4);
    _soft.color = Color.fromRGBO(255, 205, 75, .10 + .05 * pulse);
    canvas.drawOval(const Rect.fromLTWH(-38, 19, 76, 22), _soft);
    _stroke.color = const Color(0xD9FFD45B);
    _stroke.strokeWidth = 1.6;
    canvas.drawArc(
      const Rect.fromLTWH(-36, 20, 72, 20),
      time * .8,
      math.pi * .85,
      false,
      _stroke,
    );
    canvas.drawArc(
      const Rect.fromLTWH(-36, 20, 72, 20),
      time * .8 + math.pi,
      math.pi * .85,
      false,
      _stroke,
    );
    _stroke.color = Color.fromRGBO(255, 227, 140, .18 + .15 * pulse);
    _stroke.strokeWidth = 1;
    canvas.save();
    canvas.translate(0, -3);
    canvas.rotate(time * .12);
    canvas.scale(1 + pulse * .04);
    canvas.drawPath(_rays, _stroke);
    canvas.restore();
    canvas.drawPath(_laurels, _gold);
    canvas.drawPath(_ribbons, _blue);
    canvas.drawCircle(const Offset(0, -44), 12, _gold);
    canvas.drawCircle(const Offset(0, -44), 9, _light);
    canvas.save();
    canvas.translate(0, -44);
    canvas.drawPath(_star, _gold);
    canvas.restore();
    for (var i = 0; i < 6; i++) {
      final phase = (time * .28 + i * .171) % 1;
      _soft.color = Color.fromRGBO(
        255,
        240,
        180,
        math.sin(phase * math.pi) * .8,
      );
      canvas.save();
      canvas.translate(-37 + i * 14.8, -4 - phase * 45);
      canvas.scale(1.4 + math.sin(phase * math.pi) * 1.2);
      canvas.drawPath(_spark, _soft);
      canvas.restore();
    }
    canvas.restore();
  }
}
