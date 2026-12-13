import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../constants.dart';
import '../services/audio_settings_service.dart';

/// Loại hoạt cảnh cốt truyện mở đầu hoặc kết thúc học kì.
enum CutsceneType { opening, ending }

class _CutsceneSlide {
  final String imageAsset;
  final String badge;
  final String speaker;
  final String text;
  final Color flashColor;

  const _CutsceneSlide({
    required this.imageAsset,
    required this.badge,
    required this.speaker,
    required this.text,
    required this.flashColor,
  });
}

/// Màn hình Cutscene pixel-art điện ảnh: hiệu ứng chữ chạy (typewriter),
/// chuyển cảnh mượt (fade + zoom nhẹ) và lóa sáng chuyển giấc mơ / tỉnh dậy.
class CutsceneScreen extends StatefulWidget {
  const CutsceneScreen({
    super.key,
    required this.type,
    required this.onCompleted,
  });

  static const String introSeenKey = 'huit_intro_cutscene_seen_v1';

  final CutsceneType type;
  final VoidCallback onCompleted;

  static Future<bool> hasSeenIntro() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getBool(introSeenKey) ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<void> markIntroSeen() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(introSeenKey, true);
    } catch (_) {}
  }

  @override
  State<CutsceneScreen> createState() => _CutsceneScreenState();
}

class _CutsceneScreenState extends State<CutsceneScreen> {
  int _index = 0;
  bool _finished = false;
  bool _exitFlashing = false;
  int _visibleChars = 0;
  double _flashOpacity = 0.0;
  Timer? _typeTimer;

  List<_CutsceneSlide> get _slides => widget.type == CutsceneType.opening
      ? const [
          _CutsceneSlide(
            imageAsset: GameConstants.cutsceneIntro1Asset,
            badge: 'ĐÊM CUỐI KÌ • PHÒNG TRỌ SINH VIÊN',
            speaker: 'SINH VIÊN HUIT',
            text:
                'Cuối cùng cũng thi xong môn cuối... Mấy đêm thức trắng chạy deadline làm mặt mày hốc hác quá. Nằm xuống giường chợp mắt một chút thôi...',
            flashColor: Color(0xFF090A14),
          ),
          _CutsceneSlide(
            imageAsset: GameConstants.cutsceneIntro2Asset,
            badge: 'DỊCH CHUYỂN VÀO GIẤC MƠ',
            speaker: 'GIỌNG NÓI VANG VỌNG',
            text:
                'Chào mừng quay trở lại NGÀY ĐẦU TIÊN CỦA HỌC KÌ! Cánh cổng sân trường HUIT đã mở — hãy vượt qua Kiểm tra, Giữa kì, Đồ án và Thi cuối kì một lần nữa!',
            flashColor: Color(0xFF80D8FF),
          ),
        ]
      : const [
          _CutsceneSlide(
            imageAsset: GameConstants.cutsceneOutroAsset,
            badge: 'BUỔI SÁNG • TỈNH DẬY KHỎI GIẤC MƠ',
            speaker: 'SINH VIÊN HUIT',
            text:
                'Hộc... Phù! Hóa ra chỉ là một giấc mơ... Nhưng sợ thật đấy! Kì sau mình nhất định sẽ không dồn deadline tới cuối kì mới chạy nữa đâu!',
            flashColor: Color(0xFFFFF59D),
          ),
        ];

  @override
  void initState() {
    super.initState();
    _startSlideEffects();
  }

  @override
  void dispose() {
    _typeTimer?.cancel();
    super.dispose();
  }

  void _startSlideEffects() {
    _typeTimer?.cancel();
    final fullText = _slides[_index].text;
    setState(() {
      _visibleChars = 0;
      _flashOpacity = 0.72;
    });
    // Lóa sáng chuyển cảnh rồi mờ dần (tạo cảm giác điện ảnh khi vào giấc mơ / tỉnh dậy)
    Future<void>.delayed(const Duration(milliseconds: 60), () {
      if (mounted) setState(() => _flashOpacity = 0.0);
    });
    // Hiệu ứng chữ chạy từng ký tự (typewriter)
    _typeTimer = Timer.periodic(const Duration(milliseconds: 26), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_visibleChars >= fullText.length) {
        timer.cancel();
        return;
      }
      setState(() {
        _visibleChars = (_visibleChars + 2).clamp(0, fullText.length);
      });
    });
  }

  Future<void> _complete() async {
    if (_finished) return;
    _finished = true;
    _typeTimer?.cancel();
    AudioSettingsService.instance.playUiClick();
    if (widget.type == CutsceneType.opening) {
      await CutsceneScreen.markIntroSeen();
      if (mounted) {
        // Lóe sáng trắng rực rỡ khi bước qua cổng giấc mơ rồi chuyển sang Sảnh hiện dần
        setState(() {
          _exitFlashing = true;
          _flashOpacity = 1.0;
        });
        await Future<void>.delayed(const Duration(milliseconds: 280));
      }
    }
    if (mounted) widget.onCompleted();
  }

  void _next() {
    final fullText = _slides[_index].text;
    // Chạm lần 1 khi chữ đang chạy -> hiện toàn bộ câu thoại ngay lập tức
    if (_visibleChars < fullText.length) {
      _typeTimer?.cancel();
      setState(() => _visibleChars = fullText.length);
      return;
    }
    AudioSettingsService.instance.playUiClick();
    if (_index + 1 < _slides.length) {
      setState(() => _index++);
      _startSlideEffects();
    } else {
      _complete();
    }
  }

  @override
  Widget build(BuildContext context) {
    final slide = _slides[_index];
    final isLast = _index + 1 >= _slides.length;
    final shownText = slide.text.substring(
      0,
      _visibleChars.clamp(0, slide.text.length),
    );
    final isTyping = _visibleChars < slide.text.length;

    return Scaffold(
      backgroundColor: GameConstants.pixelInk,
      body: Stack(
        fit: StackFit.expand,
        children: [
          // Ảnh nền pixel-art chuyển cảnh mượt (fade + zoom Ken Burns nhẹ)
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 450),
            child: TweenAnimationBuilder<double>(
              key: ValueKey('cutscene_bg_${widget.type.name}_$_index'),
              tween: Tween(begin: 1.0, end: 1.06),
              duration: const Duration(seconds: 7),
              curve: Curves.easeOut,
              builder: (context, scale, child) =>
                  Transform.scale(scale: scale, child: child),
              child: Image.asset(
                slide.imageAsset,
                fit: BoxFit.cover,
                width: double.infinity,
                height: double.infinity,
                filterQuality: FilterQuality.none,
                errorBuilder: (_, _, _) =>
                    const ColoredBox(color: GameConstants.pixelInk),
              ),
            ),
          ),
          // Phủ tối nhẹ dưới khung thoại
          Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Color(0x55090A14),
                  Color(0x22090A14),
                  Color(0xE6090A14),
                ],
                stops: [0.0, 0.48, 1.0],
              ),
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: GameConstants.hudSurfaceColor,
                          borderRadius: BorderRadius.circular(
                            GameConstants.hudCornerRadius,
                          ),
                          border: Border.all(
                            color: GameConstants.pixelGold,
                            width: GameConstants.hudBorderWidth,
                          ),
                          boxShadow: GameConstants.hudPixelShadow,
                        ),
                        child: Text(
                          slide.badge,
                          style: GameConstants.hudTextStyle(
                            fontSize: 11,
                            color: GameConstants.pixelGold,
                          ),
                        ),
                      ),
                      TextButton(
                        key: const ValueKey('cutscene_skip_button'),
                        onPressed: _complete,
                        style: TextButton.styleFrom(
                          backgroundColor: GameConstants.hudSurfaceColor,
                          foregroundColor: GameConstants.pixelWhite,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 8,
                          ),
                          side: const BorderSide(
                            color: GameConstants.pixelPanelBorder,
                            width: GameConstants.hudBorderWidth,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(
                              GameConstants.hudCornerRadius,
                            ),
                          ),
                        ),
                        child: Text(
                          'BỎ QUA',
                          style: GameConstants.hudTextStyle(fontSize: 11.5),
                        ),
                      ),
                    ],
                  ),
                  const Spacer(),
                  // Hộp thoại pixel-art + hiệu ứng chữ chạy typewriter
                  GestureDetector(
                    onTap: _next,
                    child: Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: const Color(0xEC141526),
                        borderRadius: BorderRadius.circular(
                          GameConstants.hudModalCornerRadius,
                        ),
                        border: Border.all(
                          color: GameConstants.pixelHuitBlue,
                          width: 2.5,
                        ),
                        boxShadow: GameConstants.hudPixelShadow,
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  slide.speaker,
                                  style: GameConstants.hudTextStyle(
                                    fontSize: 12,
                                    color: GameConstants.pixelCyan,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  isTyping ? '$shownText▌' : shownText,
                                  style: GameConstants.hudTextStyle(
                                    fontSize: 13,
                                    color: GameConstants.pixelWhite,
                                    fontWeight: FontWeight.w600,
                                  ).copyWith(height: 1.4),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 12),
                          ElevatedButton(
                            key: const ValueKey('cutscene_next_button'),
                            onPressed: _next,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: GameConstants.pixelOrange,
                              foregroundColor: GameConstants.pixelInk,
                              minimumSize: const Size(112, 44),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(
                                  GameConstants.hudCornerRadius,
                                ),
                              ),
                            ),
                            child: Text(
                              isTyping
                                  ? 'HIỆN HẾT'
                                  : (isLast
                                        ? (widget.type == CutsceneType.opening
                                              ? 'VÀO GIẤC MƠ'
                                              : 'VỀ SẢNH')
                                        : 'TIẾP TỤC'),
                              style: GameConstants.hudTextStyle(
                                fontSize: 11.5,
                                color: GameConstants.pixelInk,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          // Lớp lóa chuyển cảnh điện ảnh (lóe trắng nhanh khi vào giấc mơ, tự mờ đi sau 550ms)
          IgnorePointer(
            child: AnimatedOpacity(
              opacity: _flashOpacity,
              duration: Duration(milliseconds: _exitFlashing ? 220 : 550),
              curve: _exitFlashing ? Curves.easeIn : Curves.easeOut,
              child: ColoredBox(
                color: _exitFlashing ? Colors.white : slide.flashColor,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
