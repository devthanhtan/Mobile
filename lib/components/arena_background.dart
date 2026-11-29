import 'dart:async';
import 'dart:ui' as ui;
import 'package:flame/components.dart';
import 'package:flutter/material.dart';
import '../constants.dart';
import '../game/huit_game.dart';

/// Vẽ nền bản đồ chiến trường HUIT (tỉ lệ 1280x1280 từ ảnh gốc 1024x1024):
/// Ghi (record) toàn bộ nền + vùng lề tường nhẹ + khung biên chiến đấu MỘT LẦN
/// ra ui.Picture trong onLoad() để mỗi frame chỉ replay đúng 1 lệnh drawPicture.
class ArenaBackgroundComponent extends PositionComponent
    with HasGameReference<HuitDeadlineGame> {
  ui.Picture? _bakedArenaPicture;

  static final Paint _spritePaint = Paint()..filterQuality = FilterQuality.none;
  static final Paint _fallbackPaint = Paint()..color = GameConstants.pixelInk;

  ArenaBackgroundComponent()
    : super(
        size: Vector2(GameConstants.arenaWidth, GameConstants.arenaHeight),
        priority: -10,
      );

  @override
  FutureOr<void> onLoad() async {
    await super.onLoad();
    final mapImage = await game.images.load(game.selectedStage.flameMapPath);
    _recordArenaPicture(mapImage);
  }

  /// Ghi sẵn toàn bộ lệnh vẽ nền đấu trường MỘT LẦN ra ui.Picture
  void _recordArenaPicture(ui.Image mapImage) {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);

    // 1. Vẽ ảnh bản đồ 1024x1024 phủ vừa kích thước arenaWidth x arenaHeight (FilterQuality.none)
    canvas.drawImageRect(
      mapImage,
      Rect.fromLTWH(
        0,
        0,
        mapImage.width.toDouble(),
        mapImage.height.toDouble(),
      ),
      Rect.fromLTWH(0, 0, size.x, size.y),
      _spritePaint,
    );

    // 2. Phủ tối rất nhẹ ngoài vùng playable margin (khớp phần tường, bàn ghế & kệ xung quanh 4 map)
    // Giữ độ mờ thấp (0.16) để bảng đen, giá sách, máy chủ Lab và quầy Căng-tin vẫn rõ đẹp
    const margin = GameConstants.arenaPlayableMargin;
    final outerDarkPaint = Paint()
      ..color = GameConstants.pixelShadowBlack.withValues(alpha: 0.16);
    canvas.drawRect(Rect.fromLTWH(0, 0, size.x, margin), outerDarkPaint);
    canvas.drawRect(
      Rect.fromLTWH(0, size.y - margin, size.x, margin),
      outerDarkPaint,
    );
    canvas.drawRect(
      Rect.fromLTWH(0, margin, margin, size.y - margin * 2),
      outerDarkPaint,
    );
    canvas.drawRect(
      Rect.fromLTWH(size.x - margin, margin, margin, size.y - margin * 2),
      outerDarkPaint,
    );

    // 3. Viền mảnh + 4 góc chữ L kiểu pixel đánh dấu ranh giới khu vực di chuyển/nảy đạn
    final playableRect = Rect.fromLTRB(
      margin,
      margin,
      size.x - margin,
      size.y - margin,
    );
    final borderPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..color = game.selectedStage.themeColor.withValues(alpha: 0.42);
    canvas.drawRect(playableRect, borderPaint);

    // 4 góc nhấn giúp người chơi dễ căn lề khi né đạn gần tường
    final cornerPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4.0
      ..strokeCap = StrokeCap.square
      ..color = game.selectedStage.themeColor.withValues(alpha: 0.78);
    const cornerLen = 28.0;
    final left = playableRect.left;
    final top = playableRect.top;
    final right = playableRect.right;
    final bottom = playableRect.bottom;

    // Góc trên-trái
    canvas.drawLine(Offset(left, top + cornerLen), Offset(left, top), cornerPaint);
    canvas.drawLine(Offset(left, top), Offset(left + cornerLen, top), cornerPaint);
    // Góc trên-phải
    canvas.drawLine(Offset(right - cornerLen, top), Offset(right, top), cornerPaint);
    canvas.drawLine(Offset(right, top), Offset(right, top + cornerLen), cornerPaint);
    // Góc dưới-trái
    canvas.drawLine(Offset(left, bottom - cornerLen), Offset(left, bottom), cornerPaint);
    canvas.drawLine(Offset(left, bottom), Offset(left + cornerLen, bottom), cornerPaint);
    // Góc dưới-phải
    canvas.drawLine(Offset(right - cornerLen, bottom), Offset(right, bottom), cornerPaint);
    canvas.drawLine(Offset(right, bottom), Offset(right, bottom - cornerLen), cornerPaint);

    _bakedArenaPicture?.dispose();
    _bakedArenaPicture = recorder.endRecording();
  }

  @override
  void render(Canvas canvas) {
    final picture = _bakedArenaPicture;
    if (picture == null) {
      canvas.drawRect(Rect.fromLTWH(0, 0, size.x, size.y), _fallbackPaint);
      return;
    }
    canvas.drawPicture(picture);
  }

  @override
  void onRemove() {
    _bakedArenaPicture?.dispose();
    _bakedArenaPicture = null;
    super.onRemove();
  }
}
