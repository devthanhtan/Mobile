import 'package:flutter/material.dart';

import '../constants.dart';

enum BossMechanic { examMarks, dragonDive, labConduits, finalVerdict }

/// Một câu hội thoại trước trận đánh Boss giữa Sinh viên HUIT và Boss màn chơi.
class BossDialogueLine {
  final bool isBoss;
  final String text;

  const BossDialogueLine({required this.isBoss, required this.text});
}

/// Thông tin màn chơi / bản đồ HUIT (1-1, 1-2, 1-3, 1-4) và Boss tương ứng
class StageInfo {
  final String id;
  final String stageCode; // '1-1', '1-2', '1-3', '1-4'
  final String name;
  final String subtitle;
  final String bossName;
  final String bossTitle;
  final String bossIntroLine;
  final List<BossDialogueLine> bossDialogues;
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
    this.bossDialogues = const [],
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
      bossDialogues: [
        BossDialogueLine(
          isBoss: true,
          text:
              'Cả lớp trật tự! Cất hết tài liệu, xé giấy đôi ra — kiểm tra 15 phút đột xuất không báo trước!',
        ),
        BossDialogueLine(
          isBoss: false,
          text:
              'Khoan đã! Mới buổi đầu học kì mà kiểm tra cái gì?! Chữ thầy còn chưa kịp khô mực nữa!',
        ),
        BossDialogueLine(
          isBoss: true,
          text:
              'Không lý do! Ai không nộp kịp trong 15 phút thì ăn ngay điểm 0 tròn trĩnh!',
        ),
        BossDialogueLine(
          isBoss: false,
          text:
              'Lần này tôi mang đủ vũ khí rồi — đừng hòng đánh úp được sinh viên HUIT!',
        ),
      ],
      bossMaxHp: 3600.0,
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
      bossDialogues: [
        BossDialogueLine(
          isBoss: true,
          text:
              'Gầm!! Kẻ nào dám gây ồn ào trong Thư viện mùa thi Giữa kì? Chưa ôn chương 1 đến 5 mà dám bước vào đây à?',
        ),
        BossDialogueLine(
          isBoss: false,
          text:
              'Em vừa chạy xong 15 phút bên Giảng đường A, còn chưa kịp uống ngụm trà sữa nữa thầy ơi!',
        ),
        BossDialogueLine(
          isBoss: true,
          text:
              'Đề giữa kì năm nay không có trong slide đâu! Hãy nếm thử ngọn lửa của câu hỏi tự luận mở!',
        ),
        BossDialogueLine(
          isBoss: false,
          text:
              'Không có trong slide thì tự suy luận! Tôi sẽ qua ải Giữa kì này ngay hôm nay!',
        ),
      ],
      bossMaxHp: 4400.0,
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
      bossDialogues: [
        BossDialogueLine(
          isBoss: true,
          text:
              'CẢNH BÁO 404! Phát hiện sinh viên chưa commit code, slide chưa làm, 23h59 sắp điểm!',
        ),
        BossDialogueLine(
          isBoss: false,
          text:
              'Ơ kìa, nãy chạy ở máy em vẫn ngon lành mà! Sao cứ tới giờ bảo vệ là tự dưng báo lỗi đỏ lòm vậy?!',
        ),
        BossDialogueLine(
          isBoss: true,
          text:
              'KHỞI ĐỘNG CHẾ ĐỘ VẤN ĐÁP HỘI ĐỒNG! Giải thích từng dòng code hoặc nhận án rớt đồ án!',
        ),
        BossDialogueLine(
          isBoss: false,
          text:
              'Máy lỗi thì đập bug, hội đồng hỏi thì trả lời — bảo vệ Đồ án này tôi gánh hết!',
        ),
      ],
      bossMaxHp: 5200.0,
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
      bossDialogues: [
        BossDialogueLine(
          isBoss: true,
          text:
              'Cuối cùng ngươi cũng tới được Hội trường Thi Cuối Kì… Mọi đêm thức trắng, mọi deadline dồn ứ đều quy tụ tại đây!',
        ),
        BossDialogueLine(
          isBoss: false,
          text:
              'Hóa ra cả học kì ác mộng này là do anh giật dây! Chỉ cần qua nốt môn cuối này là tôi sẽ tỉnh dậy!',
        ),
        BossDialogueLine(
          isBoss: true,
          text:
              'Thức tỉnh ư? Đề thi Cuối kì gồm 100% kiến thức từ đầu kì đến giờ! Hãy quỳ xuống trước dấu F vĩnh cửu!',
        ),
        BossDialogueLine(
          isBoss: false,
          text:
              'Không bao giờ có chuyện học lại đâu! Xong trận này tôi sẽ ngủ một giấc thật ngon… và kì sau quyết không dồn deadline nữa!',
        ),
      ],
      bossMaxHp: 6000.0,
      mapAssetPath: 'assets/images/${GameConstants.mapCanteenPath}',
      flameMapPath: GameConstants.mapCanteenPath,
      bossAssetPath: 'assets/images/${GameConstants.bossGolemPath}',
      flameBossPath: GameConstants.bossGolemPath,
      themeColor: Color(0xFFAB47BC),
    ),
  ];

  static StageInfo get defaultStage => availableStages.first;
}
