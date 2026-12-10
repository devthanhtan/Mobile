import 'package:flutter/material.dart';

import '../constants.dart';

enum BossMechanic { examMarks, dragonDive, labConduits, finalVerdict }

/// Thông tin màn chơi / bản đồ HUIT (1-1, 1-2, 1-3, 1-4) và Boss tương ứng
class StageInfo {
  final String id;
  final String stageCode; // '1-1', '1-2', '1-3', '1-4'
  final String name;
  final String subtitle;
  final String bossName;
  final String bossTitle;
  final String bossIntroLine;
  final double bossMaxHp;
  final String mapAssetPath; // assets/images/maps/... cho Flutter UI
  final String flameMapPath; // maps/... cho Flame
  final String bossAssetPath; // assets/images/enemy/... cho Flutter UI
  final String flameBossPath; // enemy/... cho Flame
  final Color themeColor;
  final bool bossFlies;
  final BossMechanic mechanic;

  const StageInfo({
    required this.id,
    required this.stageCode,
    required this.name,
    required this.subtitle,
    required this.bossName,
    required this.bossTitle,
    required this.bossIntroLine,
    required this.bossMaxHp,
    required this.mapAssetPath,
    required this.flameMapPath,
    required this.bossAssetPath,
    required this.flameBossPath,
    required this.themeColor,
    this.bossFlies = false,
    this.mechanic = BossMechanic.examMarks,
  });

  static const List<StageInfo> availableStages = [
    StageInfo(
      id: 'exam_hall',
      bossFlies: true,
      stageCode: '1-1',
      name: 'Kiểm Tra Thường Xuyên',
      subtitle: 'Giảng đường A HUIT • Ải mở đầu',
      bossName: 'Sổ Kiểm Tra Đột Xuất',
      bossTitle: 'BOSS KIỂM TRA 15 PHÚT',
      bossIntroLine: '“Lấy giấy đôi ra! Hôm nay kiểm tra 15 phút đột xuất không báo trước!”',
      bossMaxHp: 1800.0,
      mapAssetPath: 'assets/images/${GameConstants.mapExamHallPath}',
      flameMapPath: GameConstants.mapExamHallPath,
      bossAssetPath: 'assets/images/${GameConstants.bossFinalExamPath}',
      flameBossPath: GameConstants.bossFinalExamPath,
      themeColor: Color(0xFFFF7043),
    ),
    StageInfo(
      id: 'library',
      mechanic: BossMechanic.dragonDive,
      bossFlies: true,
      stageCode: '1-2',
      name: 'Thi Giữa Kì',
      subtitle: 'Thư viện HUIT • Ôn tập cấp tốc',
      bossName: 'Giám Thị Rồng Giữa Kì',
      bossTitle: 'BOSS GIỮA KÌ THƯ VIỆN',
      bossIntroLine: '“Chào mừng tới Thư viện! Chưa ôn chương 1–5 thì đừng hòng qua ải Giữa kì!”',
      bossMaxHp: 2200.0,
      mapAssetPath: 'assets/images/${GameConstants.mapLibraryPath}',
      flameMapPath: GameConstants.mapLibraryPath,
      bossAssetPath: 'assets/images/${GameConstants.bossDragonDeanPath}',
      flameBossPath: GameConstants.bossDragonDeanPath,
      themeColor: Color(0xFFFFCA28),
    ),
    StageInfo(
      id: 'lab',
      mechanic: BossMechanic.labConduits,
      stageCode: '1-3',
      name: 'Bảo Vệ Đồ Án',
      subtitle: 'Phòng Lab Công Nghệ HUIT',
      bossName: 'Cỗ Máy Đồ Án Quá Tải',
      bossTitle: 'BOSS DEADLINE ĐỒ ÁN',
      bossIntroLine: '“ERROR 404! Code chưa commit, slide chưa làm — chuẩn bị bảo vệ Đồ án đi!”',
      bossMaxHp: 2600.0,
      mapAssetPath: 'assets/images/${GameConstants.mapLabPath}',
      flameMapPath: GameConstants.mapLabPath,
      bossAssetPath: 'assets/images/${GameConstants.bossBlueprintPath}',
      flameBossPath: GameConstants.bossBlueprintPath,
      themeColor: Color(0xFF29B6F6),
    ),
    StageInfo(
      id: 'canteen',
      mechanic: BossMechanic.finalVerdict,
      stageCode: '1-4',
      name: 'Thi Cuối Kì',
      subtitle: 'Hội trường lớn HUIT • Ải cuối cùng',
      bossName: 'Chúa Tể Thi Cuối Kì',
      bossTitle: 'BOSS THI CUỐI KÌ HUIT',
      bossIntroLine: '“Thời khắc cuối cùng đã điểm! Hãy nếm trải sức mạnh của dấu F Cuối Kì!”',
      bossMaxHp: 3000.0,
      mapAssetPath: 'assets/images/${GameConstants.mapCanteenPath}',
      flameMapPath: GameConstants.mapCanteenPath,
      bossAssetPath: 'assets/images/${GameConstants.bossGolemPath}',
      flameBossPath: GameConstants.bossGolemPath,
      themeColor: Color(0xFFAB47BC),
    ),
  ];

  static StageInfo get defaultStage => availableStages.first;
}
