import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../constants.dart';

/// Reusable onboarding: shown before the first lobby visit, replayable later.
class GameHelpDialog extends StatefulWidget {
  static const seenKey = 'huit_game_help_completed_v1';
  const GameHelpDialog({super.key});

  static Future<bool> shouldShowFirstRun() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getBool(seenKey) != true;
    } catch (_) {
      return false;
    }
  }

  static Future<void> markSeen() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(seenKey, true);
    } catch (_) {}
  }

  static Future<void> showOnFirstPlay(BuildContext context) async {
    SharedPreferences? prefs;
    try {
      prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(seenKey) == true) return;
    } catch (_) {
      // Help remains available even when local storage is unavailable.
    }
    if (!context.mounted) return;
    await show(context);
    if (!context.mounted) return;
    // Both completing and skipping count as seeing the first-play guide.
    try {
      await prefs?.setBool(seenKey, true);
    } catch (_) {}
  }

  static Future<bool> show(BuildContext context) async {
    return await showDialog<bool>(
          context: context,
          barrierDismissible: false,
          builder: (_) => const GameHelpDialog(),
        ) ??
        false;
  }

  @override
  State<GameHelpDialog> createState() => _GameHelpDialogState();
}

class _GameHelpDialogState extends State<GameHelpDialog> {
  int _step = 0;
  static const _steps = [
    (
      title: 'Chuẩn bị trong sảnh',
      icon: Icons.backpack_rounded,
      tips: [
        'Chạm khung nhân vật ở góc trái để mở Kho. Chọn trang bị và vật phẩm ĐRL cho nhân vật.',
        'Cửa hàng chỉ mua và nâng cấp. Đồ mua nằm trong Kho; mỗi món chỉ trang bị cho một nhân vật. Tháo ở lớp cũ trước khi chuyển sang lớp khác.',
        'Đến gần đồng đội, nhấn Tương tác để đổi lớp. Mỗi lớp có một vũ khí đặc trưng và một kỹ năng riêng.',
        'Nhấn Màn chơi hoặc vào cổng để chọn map và bắt đầu trận mới.',
      ],
    ),
    (
      title: 'Di chuyển và chiến đấu',
      icon: Icons.sports_esports_rounded,
      tips: [
        'Kéo cần trái để di chuyển. Giữ nút Bắn bên phải để tấn công.',
        'Vũ khí tự động ngắm mục tiêu gần nhất trong tầm khi bạn giữ nút Bắn.',
        'Nhấn tia sét để Dash né đòn.',
        'Kỹ năng: IT đặt laptop hỗ trợ; Thực phẩm tạo vùng hồi phục; Kinh tế tạo lá chắn phản đòn. Kỹ năng tốn Chất Xám và có hồi chiêu.',
        'Cài đặt → Điều khiển: kéo vị trí, đổi kích thước và đặt chồng nút theo ý bạn rồi Lưu.',
      ],
    ),
    (
      title: 'Thẻ nâng cấp và tiến hóa',
      icon: Icons.auto_awesome_rounded,
      tips: [
        'Hạ 20/40/60/80 quái để chọn 1 trong 3 thẻ. Tối đa 4 thẻ trong trận; thẻ chỉ nhận khi chơi, không mua ở cửa hàng.',
        'Bút: Phân nhánh + Nảy. Laptop: Sát thương + Chất Xám. USB: Nảy + Tốc độ.',
        'Trà sữa: Sách hộ vệ + Chất Xám. Giáo trình: Sách hộ vệ + Máu. Đủ cặp thẻ sẽ tiến hóa vũ khí của lớp đang chơi.',
        'Đạn nảy giảm sát thương mỗi lần bật. Tia phụ không hút máu; trà sữa hồi máu có giới hạn.',
        'Nút cúp trong sảnh có thành tựu và bộ sưu tập. Hoàn thành đủ cả bốn màn để mở thử thách.',
      ],
    ),
    (
      title: 'Sinh tồn và lưu trận',
      icon: Icons.emoji_events_rounded,
      tips: [
        'Bàn và kệ chặn người/đạn. Laser vàng cảnh báo trước khi gây sát thương; sàn ướt làm trượt chân. Quái bay vượt vật cản.',
        'Sự kiện có mục tiêu và thời hạn. Có thể bỏ qua; nhận thử thách sẽ tăng áp lực, không phải buff miễn phí.',
        'Mì hồi máu; cà phê hồi Chất Xám, tăng tốc trong 6 giây; khiên đỡ đòn. Đồ chưa nhặt sẽ mất sau một thời gian.',
        'Trận thường sinh tồn 2 phút rồi gặp boss. Hạ boss, mở Balo Lớn, nhặt thưởng và qua cổng về sảnh để hoàn thành màn.',
        'Tạm dừng hoặc rời game sẽ lưu thế trận. Tiếp tục giữ máu, thời gian, quái, đồ rơi và hiệu ứng còn lại. Thắng hoặc thua kết thúc lượt.',
      ],
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final step = _steps[_step];
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      backgroundColor: GameConstants.cardColor,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 620,
          maxHeight: MediaQuery.sizeOf(context).height - 24,
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'HƯỚNG DẪN ${_step + 1}/${_steps.length}',
                      style: GameConstants.hudTextStyle(
                        fontSize: 15,
                        color: GameConstants.hudGoldColor,
                      ),
                    ),
                  ),
                  IconButton(
                    key: const Key('help_close'),
                    tooltip: 'Đóng hướng dẫn',
                    onPressed: () => Navigator.of(context).pop(false),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            step.icon,
                            color: GameConstants.pixelCyan,
                            size: 32,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              step.title,
                              style: GameConstants.hudTextStyle(fontSize: 18),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      for (final tip in step.tips)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Text(
                            '• $tip',
                            style: GameConstants.hudTextStyle(
                              fontSize: 13,
                              height: 1.5,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                alignment: WrapAlignment.end,
                spacing: 8,
                runSpacing: 4,
                children: [
                  if (_step > 0)
                    OutlinedButton(
                      key: const Key('help_previous'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: GameConstants.pixelWhite,
                        minimumSize: const Size(112, 48),
                      ),
                      onPressed: () => setState(() => _step--),
                      child: const Text('Quay lại'),
                    ),
                  FilledButton(
                    key: const Key('help_next'),
                    style: FilledButton.styleFrom(
                      backgroundColor: GameConstants.accentColor,
                      foregroundColor: GameConstants.pixelInk,
                      minimumSize: const Size(120, 48),
                    ),
                    onPressed: () {
                      if (_step < _steps.length - 1) {
                        setState(() => _step++);
                      } else {
                        Navigator.of(context).pop(true);
                      }
                    },
                    child: Text(
                      _step == _steps.length - 1 ? 'Đã hiểu' : 'Tiếp theo',
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
