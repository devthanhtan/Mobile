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

/// Immutable snapshot: buying equipment in the lobby never changes a live run.
class MatchLoadout {
  final int penLevel, armorLevel, bootsLevel;
  final List<RunUpgrade> buffs;
  const MatchLoadout({
    this.penLevel = 0,
    this.armorLevel = 0,
    this.bootsLevel = 0,
    this.buffs = const [],
  });

  HeroStats statsFor(PlayerClassInfo hero) => HeroStats(
    maxHp:
        hero.maxHp +
        armorLevel * 10 +
        (buffs.contains(RunUpgrade.vitality) ? 20 : 0),
    damageMultiplier:
        hero.damageMultiplier *
        (1 + penLevel * .06) *
        (buffs.contains(RunUpgrade.focus) ? 1.15 : 1),
    moveSpeed:
        hero.moveSpeed *
        (1 + bootsLevel * .03) *
        (buffs.contains(RunUpgrade.agility) ? 1.08 : 1),
    dashCooldown: buffs.contains(RunUpgrade.reflex) ? 7 : 8,
  );
}

class HeroStats {
  final double maxHp, damageMultiplier, moveSpeed, dashCooldown;
  const HeroStats({
    required this.maxHp,
    required this.damageMultiplier,
    required this.moveSpeed,
    required this.dashCooldown,
  });
}
