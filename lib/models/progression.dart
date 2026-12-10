import 'player_class.dart';

/// One item per slot. Levels and prices are kept here, outside UI/combat code.
enum Equipment {
  pen('Bút xung điện', 'Sát thương', 'gear_pen.png', 120),
  armor('Áo giáp thực hành', 'Máu tối đa', 'gear_armor.png', 100),
  boots('Giày vượt deadline', 'Tốc độ chạy', 'gear_boots.png', 90);

  const Equipment(this.title, this.stat, this.image, this.price);
  final String title, stat, image;
  final int price;
  static const maxLevel = 3;
  String get asset => 'assets/images/item/$image';
  int costAt(int ownedLevel) => price * (ownedLevel + 2) ~/ 2;
  String bonus(int level) => switch (this) {
    pen => '+${level * 6}% sát thương',
    armor => '+${level * 10} HP',
    boots => '+${level * 3}% tốc độ',
  };
}

/// Vật phẩm cao cấp tại Trung tâm Hỗ trợ Sinh viên, mua bằng Điểm Rèn Luyện.
enum TrainingPerk {
  scholarship('Học bổng Chất Xám', '+25 Chất Xám tối đa', 2),
  vipLibrary('Thẻ VIP Thư Viện', '+15% Sát thương vĩnh viễn', 3),
  fiveGoodStudent('Sinh viên 5 Tốt', '+30 HP tối đa mỗi trận', 3);

  const TrainingPerk(this.title, this.effect, this.trainingCost);
  final String title;
  final String effect;
  final int trainingCost;
}

/// Immutable snapshot: buying equipment in the lobby never changes a live run.
class MatchLoadout {
  final int penLevel, armorLevel, bootsLevel;
  final List<RunUpgrade> buffs;
  final List<TrainingPerk> trainingPerks;
  const MatchLoadout({
    this.penLevel = 0,
    this.armorLevel = 0,
    this.bootsLevel = 0,
    this.buffs = const [],
    this.trainingPerks = const [],
  });

  Map<String, dynamic> toJson() => {
    'pen': penLevel,
    'armor': armorLevel,
    'boots': bootsLevel,
    'buffs': buffs.map((e) => e.name).toList(),
    'perks': trainingPerks.map((e) => e.name).toList(),
  };
  factory MatchLoadout.fromJson(Map data) => MatchLoadout(
    penLevel: data['pen'] is num ? (data['pen'] as num).toInt().clamp(0, 3) : 0,
    armorLevel: data['armor'] is num
        ? (data['armor'] as num).toInt().clamp(0, 3)
        : 0,
    bootsLevel: data['boots'] is num
        ? (data['boots'] as num).toInt().clamp(0, 3)
        : 0,
    buffs: RunUpgrade.values
        .where((v) => (data['buffs'] as List? ?? []).contains(v.name))
        .toList(),
    trainingPerks: TrainingPerk.values
        .where((v) => (data['perks'] as List? ?? []).contains(v.name))
        .toList(),
  );

  HeroStats statsFor(PlayerClassInfo hero) => HeroStats(
    maxHp:
        hero.maxHp +
        armorLevel * 10 +
        (buffs.contains(RunUpgrade.vitality) ? 20 : 0) +
        (trainingPerks.contains(TrainingPerk.fiveGoodStudent) ? 30 : 0),
    maxBrainpower:
        hero.maxBrainpower +
        (buffs.contains(RunUpgrade.brainpower) ? 20 : 0) +
        (trainingPerks.contains(TrainingPerk.scholarship) ? 25 : 0),
    damageMultiplier:
        hero.damageMultiplier *
        (1 + penLevel * .06) *
        (buffs.contains(RunUpgrade.focus) ? 1.15 : 1) *
        (trainingPerks.contains(TrainingPerk.vipLibrary) ? 1.15 : 1),
    moveSpeed:
        hero.moveSpeed *
        (1 + bootsLevel * .03) *
        (buffs.contains(RunUpgrade.agility) ? 1.08 : 1),
    dashCooldown: buffs.contains(RunUpgrade.reflex) ? 7 : 8,
  );
}

class HeroStats {
  final double maxHp, maxBrainpower, damageMultiplier, moveSpeed, dashCooldown;
  const HeroStats({
    required this.maxHp,
    this.maxBrainpower = 50.0,
    required this.damageMultiplier,
    required this.moveSpeed,
    required this.dashCooldown,
  });
}
