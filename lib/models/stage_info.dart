import 'package:flutter/material.dart';

import '../constants.dart';
import 'player_class.dart';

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
  final Map<PlayerClassType, List<BossDialogueLine>> classBossDialogues;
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
    this.classBossDialogues = const {},
    required this.bossMaxHp,
    required this.mapAssetPath,
    required this.flameMapPath,
    required this.bossAssetPath,
    required this.flameBossPath,
    required this.themeColor,
    this.bossFlies = false,
    this.mechanic = BossMechanic.examMarks,
  });

  /// Lấy kịch bản hội thoại riêng theo từng ngành sinh viên (mặc định dùng `bossDialogues`)
  List<BossDialogueLine> dialoguesFor(PlayerClassType classType) {
    final custom = classBossDialogues[classType];
    if (custom != null && custom.isNotEmpty) {
      return custom;
    }
    return bossDialogues;
  }

  static const List<StageInfo> availableStages = [
    StageInfo(
      id: 'exam_hall',
      bossFlies: true,
      stageCode: '1-1',
      name: 'Kiểm Tra Thường Xuyên',
      subtitle: 'Giảng đường A HUIT • Ải mở đầu',
      bossName: 'Sổ Kiểm Tra Đột Xuất',
      bossTitle: 'BOSS KIỂM TRA 15 PHÚT',
      bossIntroLine:
          '“Lấy giấy đôi ra! Hôm nay kiểm tra 15 phút đột xuất không báo trước!”',
      bossDialogues: [
        BossDialogueLine(
          isBoss: true,
          text:
              'Cả lớp giữ trật tự! Cất hết tài liệu, lấy giấy đôi — thử thách kiểm tra 15 phút đột xuất bắt đầu!',
        ),
        BossDialogueLine(
          isBoss: false,
          text:
              'Mới đầu học kì mà đã có bài kiểm tra bất ngờ rồi sao! May là mình vẫn nhớ bài thầy cô giảng!',
        ),
        BossDialogueLine(
          isBoss: true,
          text:
              'Không có ngoại lệ! Ai không hoàn thành kịp trong 15 phút sẽ nhận ngay điểm 0 đấy!',
        ),
        BossDialogueLine(
          isBoss: false,
          text:
              'Mình đã chuẩn bị đầy đủ rồi — quyết tâm vượt qua thử thách 15 phút này thật gọn gàng!',
        ),
      ],
      classBossDialogues: {
        PlayerClassType.it: [
          BossDialogueLine(
            isBoss: true,
            text:
                'Cả lớp trật tự! Cất hết tài liệu, lấy giấy đôi — kiểm tra 15 phút đột xuất, cấm mở laptop!',
          ),
          BossDialogueLine(
            isBoss: false,
            text:
                'Trời ơi! Cả đời mình quen gõ phím với Ctrl+C, Ctrl+V — giờ bắt viết code bằng tay trên giấy đôi là hơi "xanh mặt" rồi đó!',
          ),
          BossDialogueLine(
            isBoss: true,
            text:
                'Không có trình biên dịch nhắc lỗi đâu! Thiếu đúng một dấu chấm phẩy ; cũng bị trừ điểm ngay lập tức!',
          ),
          BossDialogueLine(
            isBoss: false,
            text:
                'May là mình vẫn nhớ bài thầy cô giảng! Rút Bút Bi Thần Tốc ra "biên dịch" bằng cơm luôn!',
          ),
        ],
        PlayerClassType.food: [
          BossDialogueLine(
            isBoss: true,
            text:
                'Cả lớp trật tự! Cất hết đồ ăn thức uống, lấy giấy đôi ra kiểm tra 15 phút đột xuất!',
          ),
          BossDialogueLine(
            isBoss: false,
            text:
                'Khoan đã! Mình vừa mua ly trà sữa full topping nạp năng lượng, còn chưa kịp hút viên trân châu nào luôn đó!',
          ),
          BossDialogueLine(
            isBoss: true,
            text:
                'Hết giờ nạp đường rồi! 15 phút bắt đầu, ai nộp trễ là điểm 0 tròn trĩnh chờ sẵn!',
          ),
          BossDialogueLine(
            isBoss: false,
            text:
                'Đang đói mà gặp đề đột xuất thì hơi căng… Nhưng dân Thực Phẩm có trà sữa chống lưng, tới công chuyện luôn!',
          ),
        ],
        PlayerClassType.eco: [
          BossDialogueLine(
            isBoss: true,
            text:
                'Cả lớp cất điện thoại! Hôm nay kiểm tra 15 phút đột xuất không báo trước!',
          ),
          BossDialogueLine(
            isBoss: false,
            text:
                'Kiểm tra bất ngờ thế này là vi phạm quy trình "quản trị rủi ro" rồi! Cho mình xin deal dời sang tuần sau được không?',
          ),
          BossDialogueLine(
            isBoss: true,
            text:
                'Miễn thương lượng! Trong bài kiểm tra này chỉ có kiến thức vững mới đổi được điểm cao!',
          ),
          BossDialogueLine(
            isBoss: false,
            text:
                'Không đàm phán được thì dùng "chiến lược thực lực" vậy — vung USB Phi Tiêu chốt đơn điểm 10!',
          ),
        ],
      },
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
      bossIntroLine:
          '“Chào mừng tới Thư viện! Chưa ôn chương 1–5 thì đừng hòng qua ải Giữa kì!”',
      bossDialogues: [
        BossDialogueLine(
          isBoss: true,
          text:
              'GẦM!! Mùa thi Giữa kì đã tới! Chưa ôn kĩ chương 1 đến chương 5 mà dám bước vào Thư viện à?',
        ),
        BossDialogueLine(
          isBoss: false,
          text:
              'Mình vừa vượt qua ải kiểm tra 15 phút bên Giảng đường A, vẫn đang giữ trọn phong độ ôn thi đây!',
        ),
        BossDialogueLine(
          isBoss: true,
          text:
              'Đề Giữa kì có cả câu hỏi mở rộng ngoài slide! Hãy chứng minh bản lĩnh trước ngọn lửa tự luận!',
        ),
        BossDialogueLine(
          isBoss: false,
          text:
              'Đã nắm vững nền tảng thầy cô truyền đạt rồi thì tự luận mở cũng không làm khó được mình!',
        ),
      ],
      classBossDialogues: {
        PlayerClassType.it: [
          BossDialogueLine(
            isBoss: true,
            text:
                'GẦM!! Vào Thư viện ôn Giữa kì mà quạt laptop của ngươi kêu như máy bay sắp cất cánh vậy?!',
          ),
          BossDialogueLine(
            isBoss: false,
            text:
                'Oan quá! Mình mới mở có 47 tab Chrome với 2 cái IDE thôi mà, máy nó hơi "thở gấp" xíu chứ bộ!',
          ),
          BossDialogueLine(
            isBoss: true,
            text:
                'Đề Giữa kì đóng mạng, tắt Wi-Fi, cấm hỏi AI! Hãy nếm thử sức nóng của câu hỏi tự luận mở!',
          ),
          BossDialogueLine(
            isBoss: false,
            text:
                'Mất mạng thì hơi run nhẹ… nhưng "RAM" trong đầu mình vẫn còn đủ bài thầy cô dạy để xử đẹp ải Giữa kì này!',
          ),
        ],
        PlayerClassType.food: [
          BossDialogueLine(
            isBoss: true,
            text:
                'GẦM!! Ai dám mang mùi trà sữa thơm lừng vào khu tự học yên tĩnh giữa mùa thi Giữa kì?!',
          ),
          BossDialogueLine(
            isBoss: false,
            text:
                'Thức đêm học thuộc tên 200 loại vi sinh vật mà không có trà sữa thì mình "hóa thạch" ngay tại bàn luôn đó!',
          ),
          BossDialogueLine(
            isBoss: true,
            text:
                'Chưa thuộc hết chương 1 đến 5 mà đã lo uống! Hãy đối mặt với ngọn lửa câu hỏi tự luận ngoài slide!',
          ),
          BossDialogueLine(
            isBoss: false,
            text:
                'Đề thi càng "nóng" càng dễ khét! Để mình hạ nhiệt con Rồng Giữa kì này bằng cơn mưa trà sữa!',
          ),
        ],
        PlayerClassType.eco: [
          BossDialogueLine(
            isBoss: true,
            text:
                'GẦM!! Giữa kì tới sát nút rồi mà giờ này mới lết vào Thư viện tìm chỗ ngồi à?!',
          ),
          BossDialogueLine(
            isBoss: false,
            text:
                'Mình đi sớm lắm rồi mà! Tại mấy bạn sinh viên HUIT chăm quá, giữ chỗ bằng đúng một cây bút bi từ 6 giờ sáng!',
          ),
          BossDialogueLine(
            isBoss: true,
            text:
                'Đừng viện cớ! Chưa thuộc công thức từ chương 1 đến chương 5 thì khó lòng bước qua ngọn lửa của ta!',
          ),
          BossDialogueLine(
            isBoss: false,
            text:
                'Công thức trọng tâm thầy cô dặn mình nhớ hết rồi — phần nào lỡ quên thì dùng kỹ năng "phân tích định tính" tới bến luôn!',
          ),
        ],
      },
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
      bossIntroLine:
          '“ERROR 404! Code chưa commit, slide chưa làm — chuẩn bị bảo vệ Đồ án đi!”',
      bossDialogues: [
        BossDialogueLine(
          isBoss: true,
          text:
              'CẢNH BÁO 404! Hạn chót 23h59 sắp điểm — hệ thống phát hiện đồ án vẫn còn lỗi cần hoàn thiện!',
        ),
        BossDialogueLine(
          isBoss: false,
          text:
              'Đúng lúc sắp bảo vệ lại phát sinh sự cố! Bình tĩnh nào, mình sẽ kiểm tra và xử lý dứt điểm từng lỗi một!',
        ),
        BossDialogueLine(
          isBoss: true,
          text:
              'KÍCH HOẠT MÔ PHỎNG PHẢN BIỆN! Chứng minh ngươi thật sự làm chủ đồ án này!',
        ),
        BossDialogueLine(
          isBoss: false,
          text:
              'Tâm huyết cả học kì đặt hết ở đây rồi — sẵn sàng bảo vệ Đồ án thật thuyết phục!',
        ),
      ],
      classBossDialogues: {
        PlayerClassType.it: [
          BossDialogueLine(
            isBoss: true,
            text:
                'BÍP BÍP! ERROR 404! Phát hiện 99 lỗi đỏ, 0 dòng comment và lịch sử lưu bài ghi "fix_lan_cuoi_12"!',
          ),
          BossDialogueLine(
            isBoss: false,
            text:
                'Ơ kìa! Tối qua chạy ở máy mình mượt như lụa mà, sao cứ sát giờ nộp bài là tự dưng báo lỗi đỏ lòm vậy?!',
          ),
          BossDialogueLine(
            isBoss: true,
            text:
                'KÍCH HOẠT PHẢN BIỆN TỰ ĐỘNG! Giải thích đoạn code viết lúc 3 giờ sáng này chạy kiểu gì, không thì quá hạn 23h59!',
          ),
          BossDialogueLine(
            isBoss: false,
            text:
                'Thú thật là code lúc 3 giờ sáng chỉ có mình với trời biết nó chạy kiểu gì… Giờ bật chế độ "fix bug thần tốc" luôn!',
          ),
        ],
        PlayerClassType.food: [
          BossDialogueLine(
            isBoss: true,
            text:
                'CẢNH BÁO LAB! Mẫu thí nghiệm lên men quá đà, độ pH nhảy múa loạn xạ, sắp tới 23h59 khóa cổng nộp báo cáo!',
          ),
          BossDialogueLine(
            isBoss: false,
            text:
                'Trời ơi, mình canh nồi mẫu cả tuần trời rồi — đừng có tự dưng đổi màu ngay phút 89 chứ!',
          ),
          BossDialogueLine(
            isBoss: true,
            text:
                'KẾT QUẢ CHƯA ĐẠT CHUẨN! Yêu cầu làm lại toàn bộ quy trình thí nghiệm ngay trong đêm nay!',
          ),
          BossDialogueLine(
            isBoss: false,
            text:
                'Làm lại từ bước 1 lúc nửa đêm chắc xỉu tại phòng Lab! Để mình "thanh trùng" luôn cỗ máy khó ở này cho nhanh!',
          ),
        ],
        PlayerClassType.eco: [
          BossDialogueLine(
            isBoss: true,
            text:
                'CẢNH BÁO QUÁ TẢI! File slide nặng 2GB, còn bảng cân đối kế toán vẫn đang lệch đúng… 500 đồng!',
          ),
          BossDialogueLine(
            isBoss: false,
            text:
                'Lệch có 500 đồng lẻ mà mình dò sổ từ tối qua đến giờ muốn hoa mắt! Cho mình tự bỏ tiền túi bù vào được không?!',
          ),
          BossDialogueLine(
            isBoss: true,
            text:
                'LỆCH 1 ĐỒNG CŨNG PHẢI DÒ LẠI! Khởi động bài kiểm tra phản biện số liệu không khoan nhượng!',
          ),
          BossDialogueLine(
            isBoss: false,
            text:
                'Hết cứu rồi! Rà lại từng con số, vung USB Phi Tiêu cân bằng lại sổ sách ngay trong đêm nay!',
          ),
        ],
      },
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
      bossIntroLine:
          '“Thời khắc cuối cùng đã điểm! Hãy nếm trải sức mạnh của dấu F Cuối Kì!”',
      bossDialogues: [
        BossDialogueLine(
          isBoss: true,
          text:
              'Cuối cùng ngươi cũng tới được Hội trường Thi Cuối Kì… Mọi đêm thức trắng và áp lực học kì đều quy tụ tại đây!',
        ),
        BossDialogueLine(
          isBoss: false,
          text:
              'Chỉ cần vượt qua thử thách cuối cùng này nữa thôi là mình sẽ khép lại học kì thật trọn vẹn!',
        ),
        BossDialogueLine(
          isBoss: true,
          text:
              'Đề Cuối kì tổng hợp 100% kiến thức từ đầu kì đến giờ! Liệu ngươi có đứng vững trước áp lực phòng thi?',
        ),
        BossDialogueLine(
          isBoss: false,
          text:
              'Không bao giờ bỏ cuộc đâu! Xong kì thi này mình sẽ nghỉ ngơi thật tốt — và học kì sau quyết không dồn deadline nữa!',
        ),
      ],
      classBossDialogues: {
        PlayerClassType.it: [
          BossDialogueLine(
            isBoss: true,
            text:
                'Cuối cùng ngươi cũng lết tới Hội trường Thi Cuối Kì… Mọi đêm thức trắng và deadline dồn ứ đều tụ hội tại đây!',
          ),
          BossDialogueLine(
            isBoss: false,
            text:
                'Thì ra "trùm cuối" đứng sau cả học kì ác mộng này là ngươi! Chỉ cần "kill process" xong ải này là mình được ngủ bù rồi!',
          ),
          BossDialogueLine(
            isBoss: true,
            text:
                'Ngây thơ! Đề Cuối kì gom 100% kiến thức từ tuần 1 đến tuần 15 — hãy dè chừng bóng ma của điểm F!',
          ),
          BossDialogueLine(
            isBoss: false,
            text:
                'Với dân CNTT, chữ F là viết tắt của "Fix xong hết"! Đẩy CPU lên 100%, quyết không đóng tiền học lại!',
          ),
        ],
        PlayerClassType.food: [
          BossDialogueLine(
            isBoss: true,
            text:
                'Chào mừng đến Hội trường Thi Cuối Kì! Nơi mọi sinh viên thiếu ngủ phải đối diện với cơn ác mộng mang tên điểm F!',
          ),
          BossDialogueLine(
            isBoss: false,
            text:
                'Tốn biết bao nhiêu ly cà phê với trà sữa mới lết được tới ải cuối này — đừng hòng cản đường qua môn của mình!',
          ),
          BossDialogueLine(
            isBoss: true,
            text:
                'Thức uống nạp năng lượng đã hết tác dụng rồi! Hãy nếm trải cơn buồn ngủ trước đề thi 8 trang giấy A4!',
          ),
          BossDialogueLine(
            isBoss: false,
            text:
                'Hết đường thì nạp thêm topping! Qua nốt ải Cuối kì này là đi ăn lẩu ăn mừng, quyết không nợ môn!',
          ),
        ],
        PlayerClassType.eco: [
          BossDialogueLine(
            isBoss: true,
            text:
                'Kẻ phàm trần cuối cùng cũng tới Hội trường Thi Cuối Kì… Mọi KPI học kì này sẽ được phán quyết tại đây!',
          ),
          BossDialogueLine(
            isBoss: false,
            text:
                'Xét về bài toán chi phí – lợi ích thì tiền học lại đau ví lắm, nên bằng mọi giá mình phải qua môn ngay lượt này!',
          ),
          BossDialogueLine(
            isBoss: true,
            text:
                'Ở đây không có lợi nhuận dễ dàng đâu — chỉ có áp lực phòng thi và con điểm F đỏ chót chờ kẻ lơ là!',
          ),
          BossDialogueLine(
            isBoss: false,
            text:
                'Bảng điểm của mình chỉ chấp nhận sắc xanh tăng trưởng! Chốt đơn qua môn, chinh phục gọn ải Cuối Kì!',
          ),
        ],
      },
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
