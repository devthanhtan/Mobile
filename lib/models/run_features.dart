import 'package:flutter/material.dart';

import 'player_class.dart';
import 'weapon_config.dart';
import 'stage_info.dart';

enum RunMode {
  standard('Học kỳ', 'Tiến trình thông thường'),
  resit('Thi lại', '90 giây sinh tồn; quái nhanh hơn, boss nổi giận sớm'),
  lightPack(
    'Không trang bị',
    'Chỉ dùng chỉ số lớp; không dùng trang bị và vật phẩm ĐRL',
  ),
  sandbox(
    'Test Buff',
    'Tự do bật/tắt mọi thẻ buff & gọi Boss bất cứ lúc nào để thử nghiệm',
  );

  final String title, description;
  const RunMode(this.title, this.description);
}

enum RunEvent {
  deadline(
    'Vỡ deadline',
    'Trụ đủ 25 giây và hạ ít nhất 14 quái. Quái ra nhanh hơn 65%, chạy nhanh hơn; bạn nhận thêm 15% sát thương. Thưởng 45 xu.',
    25,
    45,
  ),
  cram(
    'Áp lực phòng thi',
    'Trụ đủ 25 giây, hạ 10 quái và tổng HP bị mất không vượt 25% máu tối đa. Quái bắn dồn hơn, bạn chạy chậm 8%. Thưởng 50 xu.',
    25,
    50,
  ),
  volunteer(
    'Giữ phòng máy',
    '28 giây: giữ vòng vàng đủ 12 giây. Ra ngoài vòng sẽ mất dần tiến độ; quái xuất hiện nhanh hơn. Thưởng 55 xu.',
    28,
    55,
  );

  final String title, description;
  final double duration;
  final int reward;
  const RunEvent(this.title, this.description, this.duration, this.reward);
}

enum WeaponEvolution {
  ink(
    WeaponKind.pen,
    RunUpgrade.splitShot,
    RunUpgrade.ricochet,
    'Bút đồ án',
    'Tia chính xuyên thêm một mục tiêu',
    Color(0xFFFFD54F),
  ),
  frost(
    WeaponKind.boba,
    RunUpgrade.orbit,
    RunUpgrade.brainpower,
    'Trà sữa băng giá',
    'Tăng 25% sát thương, đạn trân châu lớn hơn và làm chậm mục tiêu',
    Color(0xFF80DEEA),
  ),
  vortex(
    WeaponKind.usb,
    RunUpgrade.ricochet,
    RunUpgrade.agility,
    'USB vòng xoáy',
    'Tia chính nảy thêm một lần và tìm quái kế bên',
    Color(0xFFCE93D8),
  ),
  turbo(
    WeaponKind.laptop,
    RunUpgrade.focus,
    RunUpgrade.brainpower,
    'Laptop tăng áp',
    'Nạp nhanh hơn 30%; tốn thêm 25% Chất Xám',
    Color(0xFF40C4FF),
  ),
  guardian(
    WeaponKind.textbook,
    RunUpgrade.orbit,
    RunUpgrade.vitality,
    'Giáo trình bảo hộ',
    'Quét rộng và xa hơn; sát thương mỗi đòn giảm 10%',
    Color(0xFFA5D6A7),
  );

  final WeaponKind weapon;
  final RunUpgrade first, second;
  final String title, description;
  final Color color;
  const WeaponEvolution(
    this.weapon,
    this.first,
    this.second,
    this.title,
    this.description,
    this.color,
  );
  /// Danh sách tiến hóa đang hoạt động cho 3 vũ khí chính của 3 ngành sinh viên
  static const List<WeaponEvolution> activeEvolutions = [ink, frost, vortex];

  static WeaponEvolution forWeapon(WeaponKind kind) => switch (kind) {
    WeaponKind.pen => ink,
    WeaponKind.boba => frost,
    WeaponKind.usb => vortex,
    WeaponKind.laptop => turbo,
    WeaponKind.textbook => guardian,
  };
}

enum Achievement {
  firstWin('Tân sinh viên vượt ải', 'Hoàn thành một màn chơi'),
  threeClasses(
    'Sinh viên toàn năng',
    'Thắng bằng cả ba lớp • mở hào quang Vinh dự',
  ),
  flawless('Thủ khoa né đòn', 'Thắng boss mà không mất HP trong giao chiến'),
  inventor('Nhà sáng chế', 'Khám phá ba tiến hóa vũ khí khác nhau');

  final String title, description;
  const Achievement(this.title, this.description);
}

class RunCheckpoint {
  final Map<String, dynamic> data;
  RunCheckpoint(Map<String, dynamic> data) : data = Map.unmodifiable(data);
  String get runId => data['runId'] as String;
  String get hero => data['hero'] as String;
  String get stage => data['stage'] as String;
  RunMode get mode => RunMode.values.firstWhere(
    (v) => v.name == data['mode'],
    orElse: () => RunMode.standard,
  );
  double number(String key, [double fallback = 0]) =>
      data[key] is num && (data[key] as num).isFinite
      ? (data[key] as num).toDouble()
      : fallback;
  static RunCheckpoint? parse(Object? raw) {
    if (raw is! Map || raw.keys.any((k) => k is! String)) return null;
    final d = Map<String, dynamic>.from(raw);
    if (![1, 2].contains(d['version']) ||
        d['runId'] is! String ||
        d['hero'] is! String ||
        d['stage'] is! String ||
        d['loadout'] is! Map ||
        d['upgrades'] is! List) {
      return null;
    }
    if (!PlayerClassType.values.any((v) => v.name == d['hero'])) return null;
    if (!StageInfo.availableStages.any((v) => v.id == d['stage'])) return null;
    final loadout = d['loadout'] as Map;
    if ([
      'buffs',
      'perks',
    ].any((k) => loadout[k] != null && loadout[k] is! List)) {
      return null;
    }
    if (['hp', 'elapsed'].any((k) => d[k] is! num || !(d[k] as num).isFinite)) {
      return null;
    }
    final cp = RunCheckpoint(d);
    if (cp.number('hp') <= 0 ||
        cp.number('elapsed') < 0 ||
        cp.number('elapsed') > 3600) {
      return null;
    }
    return cp;
  }
}

/// Chỉ đọc số hữu hạn khi khôi phục trạng thái.
extension SnapshotNumbers on Map<String, dynamic> {
  double number(String key, [double fallback = 0]) =>
      this[key] is num && (this[key] as num).isFinite
      ? (this[key] as num).toDouble()
      : fallback;
  List<Map<String, dynamic>> records(String key) => this[key] is List
      ? [
          for (final row in this[key] as List)
            if (row is Map && row.keys.every((k) => k is String))
              Map<String, dynamic>.from(row),
        ]
      : [];
}
