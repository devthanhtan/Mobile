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

/// Nâng cấp ngẫu nhiên trong trận khi diệt đủ mốc 50 quái.
enum RunUpgrade {
  focus('Ôn đúng trọng tâm', 'Sát thương +15%', Icons.auto_stories_rounded),
  vitality(
    'Thể lực mùa thi',
    'Máu tối đa +20, hồi 20 HP',
    Icons.favorite_rounded,
  ),
  brainpower(
    'Bơm Chất Xám',
    'Chất Xám tối đa +20, hồi đầy',
    Icons.psychology_rounded,
  ),
  agility(
    'Chạy kịp deadline',
    'Tốc độ di chuyển +8%',
    Icons.directions_run_rounded,
  ),
  reflex('Phản xạ sinh viên', 'Giảm 1 giây hồi Dash', Icons.bolt_rounded);

  final String title;
  final String description;
  final IconData icon;
  const RunUpgrade(this.title, this.description, this.icon);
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

  /// Mỗi lớp sinh viên dùng 1 vũ khí đặc trưng riêng kèm mức tiêu hao Chất Xám riêng.
  List<WeaponInfo> get loadout => [primaryWeapon];
  List<WeaponConfig> get weaponConfigs => [primaryWeapon];

  /// Danh sách 3 Class nhân vật Sinh viên HUIT trang bị đủ 5 vũ khí đặc trưng
  static const List<PlayerClassInfo> availableClasses = [
    PlayerClassInfo(
      type: PlayerClassType.it,
      name: 'Sinh Viên IT',
      department: 'Khoa Công Nghệ Thông Tin',
      description: 'Kính cận code xuyên đêm! Sát thương +20%, Chất Xám dồi dào. Vũ khí riêng: Bút Bi Thần Tốc (1 Chất Xám/phát).',
      spriteAssetPath: 'assets/images/${GameConstants.playerITPath}',
      flameSpritePath: GameConstants.playerITPath,
      initialWeaponName: 'Bút Bi Thần Tốc',
      initialWeaponAssetPath: 'assets/images/${GameConstants.weaponPenPath}',
      flameWeaponPath: GameConstants.weaponPenPath,
      primaryWeapon: WeaponConfig.pen,
      secondaryWeapon: WeaponConfig.laptop,
      maxHp: 100.0,
      maxBrainpower: 50.0,
      brainpowerRegen: 5.5,
      moveSpeed: 185.0,
      damageMultiplier: 1.2,
      themeColor: GameConstants.pixelCyan,
    ),
    PlayerClassInfo(
      type: PlayerClassType.food,
      name: 'Sinh Viên Thực Phẩm',
      department: 'Khoa Công Nghệ Thực Phẩm',
      description: 'Kính bảo hộ Lab & HP cao (+40% HP). Vũ khí riêng: Trà Sữa Trân Châu hồi máu (1.5 Chất Xám/phát).',
      spriteAssetPath: 'assets/images/${GameConstants.playerFoodPath}',
      flameSpritePath: GameConstants.playerFoodPath,
      initialWeaponName: 'Trà Sữa Trân Châu',
      initialWeaponAssetPath: 'assets/images/${GameConstants.weaponBobaPath}',
      flameWeaponPath: GameConstants.weaponBobaPath,
      primaryWeapon: WeaponConfig.boba,
      secondaryWeapon: WeaponConfig.textbook,
      maxHp: 140.0,
      maxBrainpower: 45.0,
      brainpowerRegen: 5.0,
      moveSpeed: 165.0,
      damageMultiplier: 1.0,
      themeColor: GameConstants.pixelEmerald,
    ),
    PlayerClassInfo(
      type: PlayerClassType.eco,
      name: 'Sinh Viên Kinh Tế',
      department: 'Khoa Quản Trị Kinh Doanh',
      description: 'Mũ vàng năng động, chạy nhanh +20%. Vũ khí riêng: USB Phi Tiêu nảy tường (2 Chất Xám/phát).',
      spriteAssetPath: 'assets/images/${GameConstants.playerEcoPath}',
      flameSpritePath: GameConstants.playerEcoPath,
      initialWeaponName: 'USB Phi Tiêu',
      initialWeaponAssetPath: 'assets/images/${GameConstants.weaponUsbPath}',
      flameWeaponPath: GameConstants.weaponUsbPath,
      primaryWeapon: WeaponConfig.usb,
      secondaryWeapon: WeaponConfig.textbook,
      maxHp: 90.0,
      maxBrainpower: 48.0,
      brainpowerRegen: 5.8,
      moveSpeed: 218.0,
      damageMultiplier: 1.0,
      themeColor: GameConstants.pixelGold,
    ),
  ];

  static PlayerClassInfo getByType(PlayerClassType type) {
    return availableClasses.firstWhere((element) => element.type == type);
  }
}
