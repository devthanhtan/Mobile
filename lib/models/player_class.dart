import 'package:flutter/material.dart';

import '../constants.dart';
import 'weapon_config.dart';
import 'weapon_info.dart';

/// Enum phân loại 3 class nhân vật Sinh viên HUIT
enum PlayerClassType {
  it, // Công nghệ thông tin (Kính cận cyan)
  food, // Công nghệ thực phẩm (Kính bảo hộ xanh lá)
  eco, // Kinh tế / Quản trị (Mũ vàng)
}

/// Phân loại thẻ buff trong trận: Kỹ năng phụ trợ diệt quái vs Buff chỉ số.
enum RunUpgradeCategory {
  skill('KỸ NĂNG'),
  stat('CHỈ SỐ');

  final String label;
  const RunUpgradeCategory(this.label);
}

/// Thẻ trong trận: mỗi thẻ chọn một lần, tối đa bốn thẻ mỗi lượt chơi.
enum RunUpgrade {
  focus(
    'Ôn đúng trọng tâm',
    'Sát thương +15%',
    Icons.auto_stories_rounded,
    RunUpgradeCategory.stat,
  ),
  vitality(
    'Thể lực mùa thi',
    'Máu tối đa +20, hồi 20 HP',
    Icons.favorite_rounded,
    RunUpgradeCategory.stat,
  ),
  brainpower(
    'Bơm Chất Xám',
    'Chất Xám tối đa +20, hồi đầy',
    Icons.psychology_rounded,
    RunUpgradeCategory.stat,
  ),
  agility(
    'Chạy kịp deadline',
    'Tốc độ di chuyển +8%',
    Icons.directions_run_rounded,
    RunUpgradeCategory.stat,
  ),
  reflex(
    'Phản xạ sinh viên',
    'Tự hồi 2 HP mỗi giây',
    Icons.healing_rounded,
    RunUpgradeCategory.stat,
  ),
  magnet(
    'Nam châm điểm cộng',
    'Tăng +80% phạm vi tự hút vật phẩm',
    Icons.attractions_rounded,
    RunUpgradeCategory.stat,
  ),
  splitShot(
    'Ghi chú phân nhánh',
    'Thêm 2 tia đạn phụ (50% ST mỗi tia)',
    Icons.call_split_rounded,
    RunUpgradeCategory.skill,
  ),
  ricochet(
    'Ý tưởng bật lại',
    'Đạn nảy thêm 1 lần (giữ 70% ST)',
    Icons.alt_route_rounded,
    RunUpgradeCategory.skill,
  ),
  orbit(
    'Giáo trình hộ vệ',
    '3 sách lớn quay nhanh quanh người (12 ST)',
    Icons.menu_book_rounded,
    RunUpgradeCategory.skill,
  ),
  labLightning(
    'Sét đánh phòng Lab',
    'Mỗi 3s giật sét (28 ST), lan tối đa 5 quái gần (50% ST)',
    Icons.flash_on_rounded,
    RunUpgradeCategory.skill,
  ),
  novaBurst(
    'Nổ bài tập nhóm',
    'Hạ quái tạo vòng nổ lan xung quanh (14 ST)',
    Icons.blur_circular_rounded,
    RunUpgradeCategory.skill,
  );

  final String title;
  final String description;
  final IconData icon;
  final RunUpgradeCategory category;
  bool get isSkill => category == RunUpgradeCategory.skill;
  const RunUpgrade(this.title, this.description, this.icon, this.category);
}

enum ClassSkill {
  it(
    'Laptop hỗ trợ',
    'Đặt laptop bắn quái trong 5 giây',
    Icons.computer_rounded,
    16,
    16,
    5,
  ),
  food(
    'Vùng dinh dưỡng',
    'Vùng 4 giây: đứng trong vùng để hồi máu, gây sát thương và làm chậm quái',
    Icons.spa_rounded,
    18,
    14,
    4,
  ),
  eco(
    'Bảo hiểm rủi ro',
    'Lá chắn 2 giây: đỡ đạn, phản sát thương quanh người',
    Icons.shield_rounded,
    20,
    14,
    2,
  );

  final String title;
  final String description;
  final IconData icon;
  final double cooldown;
  final double cost;
  final double duration;
  const ClassSkill(
    this.title,
    this.description,
    this.icon,
    this.cooldown,
    this.cost,
    this.duration,
  );
}

/// Lớp lưu trữ thông tin chỉ số, vũ khí (Data + Strategy) và hình ảnh của từng class
class PlayerClassInfo {
  final PlayerClassType type;
  final String name;
  final String department;
  final String description;
  final String spriteAssetPath; // assets/images/... dùng cho Flutter Image UI
  final String
  flameSpritePath; // Đường dẫn tương đối dùng cho Flame (player/...)
  final String initialWeaponName;
  final String initialWeaponAssetPath;
  final String
  flameWeaponPath; // Đường dẫn tương đối dùng cho Flame (weapon/...)
  final WeaponConfig primaryWeapon;
  final WeaponConfig secondaryWeapon;
  final double maxHp;
  final double maxBrainpower;
  final double brainpowerRegen;
  final double moveSpeed;
  final double damageMultiplier;
  final Color themeColor;

  const PlayerClassInfo({
    required this.type,
    required this.name,
    required this.department,
    required this.description,
    required this.spriteAssetPath,
    required this.flameSpritePath,
    required this.initialWeaponName,
    required this.initialWeaponAssetPath,
    required this.flameWeaponPath,
    required this.primaryWeapon,
    required this.secondaryWeapon,
    required this.maxHp,
    required this.maxBrainpower,
    required this.brainpowerRegen,
    required this.moveSpeed,
    required this.damageMultiplier,
    required this.themeColor,
  });

  /// Mỗi lớp sinh viên chỉ dùng 1 vũ khí đặc trưng riêng và 1 kỹ năng riêng.
  List<WeaponInfo> get loadout => weaponConfigs;
  List<WeaponConfig> get weaponConfigs => [primaryWeapon];
  ClassSkill get skill => ClassSkill.values[type.index];

  /// Danh sách 3 Class nhân vật Sinh viên HUIT trang bị đủ 5 vũ khí đặc trưng
  static const List<PlayerClassInfo> availableClasses = [
    PlayerClassInfo(
      type: PlayerClassType.it,
      name: 'Sinh Viên IT',
      department: 'Khoa Công Nghệ Thông Tin',
      description:
          'Sát thương +20%. Vũ khí: Bút Bi Thần Tốc bắn liên thanh xuyên qua 1 quái (1 CX/phát). Kỹ năng: Laptop hỗ trợ.',
      spriteAssetPath: 'assets/images/${GameConstants.playerITPath}',
      flameSpritePath: GameConstants.playerITPath,
      initialWeaponName: 'Bút Bi Thần Tốc',
      initialWeaponAssetPath: 'assets/images/${GameConstants.weaponPenPath}',
      flameWeaponPath: GameConstants.weaponPenPath,
      primaryWeapon: WeaponConfig.pen,
      secondaryWeapon: WeaponConfig.laptop,
      maxHp: 100.0,
      maxBrainpower: 100.0,
      brainpowerRegen: 1.0,
      moveSpeed: 185.0,
      damageMultiplier: 1.2,
      themeColor: GameConstants.pixelCyan,
    ),
    PlayerClassInfo(
      type: PlayerClassType.food,
      name: 'Sinh Viên Thực Phẩm',
      department: 'Khoa Công Nghệ Thực Phẩm',
      description:
          'Máu +40%. Vũ khí: Trà Sữa bắn chùm 3 trân châu nổ bong bóng làm chậm & hồi máu (1,5 CX/phát). Kỹ năng: Vùng dinh dưỡng.',
      spriteAssetPath: 'assets/images/${GameConstants.playerFoodPath}',
      flameSpritePath: GameConstants.playerFoodPath,
      initialWeaponName: 'Trà Sữa Trân Châu',
      initialWeaponAssetPath: 'assets/images/${GameConstants.weaponBobaPath}',
      flameWeaponPath: GameConstants.weaponBobaPath,
      primaryWeapon: WeaponConfig.boba,
      secondaryWeapon: WeaponConfig.textbook,
      maxHp: 140.0,
      maxBrainpower: 90.0,
      brainpowerRegen: 1.0,
      moveSpeed: 165.0,
      damageMultiplier: 1.0,
      themeColor: GameConstants.pixelEmerald,
    ),
    PlayerClassInfo(
      type: PlayerClassType.eco,
      name: 'Sinh Viên Kinh Tế',
      department: 'Khoa Quản Trị Kinh Doanh',
      description:
          'Tốc độ +20%. Vũ khí: USB Phi Tiêu xoay lớn tự nảy truy đuổi giữa các quái (2 CX/phát). Kỹ năng: Bảo hiểm rủi ro.',
      spriteAssetPath: 'assets/images/${GameConstants.playerEcoPath}',
      flameSpritePath: GameConstants.playerEcoPath,
      initialWeaponName: 'USB Phi Tiêu',
      initialWeaponAssetPath: 'assets/images/${GameConstants.weaponUsbPath}',
      flameWeaponPath: GameConstants.weaponUsbPath,
      primaryWeapon: WeaponConfig.usb,
      secondaryWeapon: WeaponConfig.textbook,
      maxHp: 90.0,
      maxBrainpower: 95.0,
      brainpowerRegen: 1.0,
      moveSpeed: 218.0,
      damageMultiplier: 1.0,
      themeColor: GameConstants.pixelGold,
    ),
  ];

  static PlayerClassInfo getByType(PlayerClassType type) {
    return availableClasses.firstWhere((element) => element.type == type);
  }
}
