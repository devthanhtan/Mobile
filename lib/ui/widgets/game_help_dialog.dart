import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../constants.dart';

/// Reusable onboarding: shown before the first lobby visit, replayable later.
class GameHelpDialog extends StatefulWidget {
  static const seenKey = 'huit_game_help_completed_v1';
  const GameHelpDialog({super.key});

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
      title: 'Chọn sinh viên, bước vào trận',
      icon: Icons.groups_rounded,
      tips: [
        'Trong sảnh, đi tới đồng đội để đổi giữa IT, Thực phẩm và Kinh tế.',
        'Mỗi sinh viên có chỉ số và hai vũ khí riêng.',
        'Nhấn Màn chơi hoặc đi vào cổng để chọn màn đã mở khóa.',
        'Nút ? để xem lại hướng dẫn. Bánh răng mở cài đặt và nút về màn hình đầu.',
      ],
    ),
    (
      title: 'Di chuyển và ngắm bắn',
      icon: Icons.control_camera_rounded,
      tips: [
        'Kéo cần tròn bên trái để di chuyển. Thả tay để dừng.',
        'Giữ nút Bắn bên phải: nhân vật tự ngắm quái gần nhất.',
        'Kéo trên nút Bắn để tự chọn hướng ngắm. Thả tay để ngừng bắn.',
      ],
    ),
    (
      title: 'Né đòn và đổi vũ khí',
      icon: Icons.bolt_rounded,
      tips: [
        'Nhấn nút tia sét để Dash né đòn; hồi chiêu mặc định 8 giây.',
        'Nhấn biểu tượng vũ khí nhỏ phía trên để đổi vũ khí.',
        'Laptop cần giữ Bắn 0,4 giây để nạp laser. Giáo trình đánh ở cự ly gần.',
      ],
    ),
    (
      title: 'Nhặt đồ, nâng cấp và thắng boss',
      icon: Icons.emoji_events_rounded,
      tips: [
        'Nhặt mì hồi máu, cà phê tăng tốc, khiên đỡ đòn. Xu chuyển vào ví khi kết thúc hoặc rời trận, kể cả thua.',
        'Hạ 70 quái: trận đấu dừng, chọn 1 trong 3 nâng cấp ngẫu nhiên. Chỉ một lần mỗi trận; chơi lại sẽ mất buff.',
        'Cửa hàng ở sảnh: mua, trang bị và nâng đồ đến cấp 3. Chuẩn bị tối đa 2 buff dùng một trận. Đấu thử boss không nhận xu hay tiêu buff.',
        'Sống sót 5 phút rồi hạ boss để thắng và mở màn tiếp theo. Nút tạm dừng ở góc trên bên phải.',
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
