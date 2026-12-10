import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Tọa độ chuẩn hóa trên vùng chơi an toàn, độc lập độ phân giải điện thoại.
enum TouchControl {
  move('Di chuyển', 124),
  shoot('Bắn', 104),
  skill('Kỹ năng', 64),
  dash('Lướt', 74),
  weapon('Đổi vũ khí', 66);

  final String title;
  final double baseSize;
  const TouchControl(this.title, this.baseSize);
}

@immutable
class ControlPlacement {
  final double x, y, scale;
  const ControlPlacement(this.x, this.y, this.scale);
  Map<String, double> toJson() => {'x': x, 'y': y, 'scale': scale};
}

class ControlSettingsService extends ChangeNotifier {
  static ControlSettingsService _instance = ControlSettingsService();
  static ControlSettingsService get instance => _instance;
  @visibleForTesting
  static void useForTesting(ControlSettingsService value) => _instance = value;
  static const storageKey = 'huit_controls_v1';
  static const minScale = .75, maxScale = 1.35;
  bool _autoAim = true;
  bool _ready = false;
  final Map<TouchControl, ControlPlacement> _layout = {};
  Future<void>? _initialization;
  SharedPreferences? _prefs;
  Future<bool> _writes = Future.value(true);
  bool get autoAimEnabled => _autoAim;
  Map<TouchControl, ControlPlacement> get layout => Map.unmodifiable(_layout);
  Future<void> init() =>
      _ready ? Future.value() : (_initialization ??= _load());

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _prefs = prefs;
      final raw = prefs.getString(storageKey);
      if (raw == null) return;
      final data = jsonDecode(raw);
      if (data is! Map) return;
      _autoAim = data['auto'] is bool ? data['auto'] as bool : true;
      final saved = data['layout'];
      if (saved is Map) {
        for (final id in TouchControl.values) {
          final v = saved[id.name];
          if (v is! Map) continue;
          double read(String key, double fallback, double low, double high) {
            final n = v[key];
            return n is num && n.isFinite
                ? n.toDouble().clamp(low, high)
                : fallback;
          }

          _layout[id] = ControlPlacement(
            read('x', .5, 0, 1),
            read('y', 1, 0, 1),
            read('scale', 1, minScale, maxScale),
          );
        }
      }
      notifyListeners();
    } catch (_) {
      /* Dữ liệu cũ/hỏng: dùng bố cục mặc định. */
    } finally {
      _ready = true;
    }
  }

  Future<bool> setAutoAim(bool enabled) async {
    await init();
    if (_autoAim == enabled) return true;
    _autoAim = enabled;
    notifyListeners();
    return _save();
  }

  Future<bool> saveLayout(Map<TouchControl, ControlPlacement> layout) async {
    await init();
    _layout
      ..clear()
      ..addAll(layout);
    notifyListeners();
    return _save();
  }

  Future<bool> _save() {
    final value = jsonEncode({
      'auto': _autoAim,
      'layout': {for (final e in _layout.entries) e.key.name: e.value.toJson()},
    });
    // Ghi theo thứ tự, không ghi trong update/render hoặc mỗi lần kéo tay.
    return _writes = _writes.then((_) async {
      try {
        return _prefs != null && await _prefs!.setString(storageKey, value);
      } catch (_) {
        return false;
      }
    });
  }

  static Rect bounds(Size size) => Rect.fromLTRB(
    8,
    math.min(112.0, size.height * .35),
    math.max(8, size.width - 8),
    math.max(112.0, size.height - 8),
  );

  Rect rectFor(
    TouchControl id,
    Size size, {
    Map<TouchControl, ControlPlacement>? draft,
  }) {
    final area = bounds(size);
    final saved = (draft ?? _layout)[id];
    final side = (id.baseSize * (saved?.scale ?? 1))
        .clamp(48.0, math.max(48.0, math.min(area.width, area.height)))
        .toDouble();
    if (saved != null) {
      return Rect.fromLTWH(
        area.left + saved.x.clamp(0, 1) * (area.width - side),
        area.top + saved.y.clamp(0, 1) * (area.height - side),
        side,
        side,
      );
    }
    final (left, bottom) = switch (id) {
      TouchControl.move => (22.0, 18.0),
      TouchControl.dash => (size.width - 96, 18.0),
      TouchControl.weapon => (size.width - 92, 102.0),
      TouchControl.shoot => (size.width - 212, 20.0),
      TouchControl.skill => (size.width - 284, 32.0),
    };
    return Rect.fromLTWH(
      left.clamp(area.left, area.right - side),
      (size.height - bottom - side).clamp(area.top, area.bottom - side),
      side,
      side,
    );
  }

  static ControlPlacement placement(Rect rect, Size size, double scale) {
    final area = bounds(size);
    return ControlPlacement(
      area.width > rect.width
          ? ((rect.left - area.left) / (area.width - rect.width)).clamp(0, 1)
          : 0,
      area.height > rect.height
          ? ((rect.top - area.top) / (area.height - rect.height)).clamp(0, 1)
          : 0,
      scale.clamp(minScale, maxScale),
    );
  }
}
