import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame/components.dart';
import 'package:flame/events.dart';
import 'package:flame/game.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../constants.dart';
import '../components/honor_aura.dart';
import '../services/adventure_service.dart';
import '../models/player_class.dart';
import '../models/weapon_config.dart';
import '../services/audio_settings_service.dart';

/// Mục tiêu tương tác gần người chơi trong sảnh chờ
class LobbyInteractionTarget {
  final bool isPortal;
  final bool isShopNpc;
  final PlayerClassInfo? hero;

  const LobbyInteractionTarget._({
    this.isPortal = false,
    this.isShopNpc = false,
    this.hero,
  });

  static const LobbyInteractionTarget none = LobbyInteractionTarget._();
  static const LobbyInteractionTarget portal = LobbyInteractionTarget._(
    isPortal: true,
  );
  static const LobbyInteractionTarget shopNpc = LobbyInteractionTarget._(
    isShopNpc: true,
  );
  factory LobbyInteractionTarget.hero(PlayerClassInfo hero) =>
      LobbyInteractionTarget._(hero: hero);

  bool get hasTarget => isPortal || isShopNpc || hero != null;
}

/// Trạng thái hoạt ảnh đơn giản của nhân vật trong phòng chờ
enum _LobbyAnimState { idle, walk, dash }

/// Bộ hoạt ảnh (đứng yên, đi bộ, lướt) cắt từ sprite sheet của nhân vật trong sảnh
class _LobbyCharacterAnimations {
  final SpriteAnimation idle;
  final SpriteAnimation walk;
  final SpriteAnimation dash;

  const _LobbyCharacterAnimations({
    required this.idle,
    required this.walk,
    required this.dash,
  });
}

/// Nền phòng chờ HUIT Safe Room (1280 x 690)
class _LobbyBackgroundComponent extends PositionComponent
    with HasGameReference<LobbyGame> {
  Sprite? _bgSprite;
  final Paint _paint = Paint()..filterQuality = FilterQuality.none;
  final Paint _fallbackPaint = Paint()..color = GameConstants.cardColor;

  _LobbyBackgroundComponent()
    : super(
        size: Vector2(LobbyGame.roomWidth, LobbyGame.roomHeight),
        priority: -10,
      );

  @override
  FutureOr<void> onLoad() async {
    await super.onLoad();
    final image = await game.images.load(GameConstants.lobbyFlameBgPath);
    _bgSprite = Sprite(image);
  }

  @override
  void render(Canvas canvas) {
    final sprite = _bgSprite;
    if (sprite != null) {
      sprite.render(canvas, size: size, overridePaint: _paint);
    } else {
      canvas.drawRect(size.toRect(), _fallbackPaint);
    }
  }
}

/// Cổng dịch chuyển trên cùng chính giữa phòng chờ để mở bản đồ chọn màn (1-1 -> 1-4)
class _PortalGateComponent extends PositionComponent {
  double _time = 0;
  bool isHighlighted = false;

  // Tạo sẵn các Paint và TextPainter để không cấp phát lại mỗi frame trong render()
  final Paint _shadowPaint = Paint()
    ..color = GameConstants.pixelShadowBlack.withValues(alpha: 0.45);
  final Paint _outerGlowPaint = Paint();
  final Paint _innerGlowPaint = Paint();
  final Paint _outerBorderPaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 2.6;
  final Paint _innerBorderPaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.6;
  final Paint _sparkPaint = Paint();
  final Paint _plaqueBgPaint = Paint()..color = GameConstants.hudSurfaceColor;
  final Paint _plaqueShadowPaint = Paint()
    ..color = GameConstants.pixelShadowBlack;
  final Paint _plaqueBorderPaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 2.0;

  late final TextPainter _idleLabel;
  late final TextPainter _activeLabel;

  _PortalGateComponent({required super.position})
    : super(size: Vector2(152, 82), anchor: Anchor.center, priority: 40) {
    _idleLabel = TextPainter(
      text: TextSpan(
        text: 'CỔNG VÀO MÀN',
        style: GameConstants.hudTextStyle(
          fontSize: 11.5,
          color: GameConstants.pixelCyan,
          fontWeight: FontWeight.w900,
          letterSpacing: 0.6,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();

    _activeLabel = TextPainter(
      text: TextSpan(
        text: '★ VÀO CỔNG 1-1 → 1-4 ★',
        style: GameConstants.hudTextStyle(
          fontSize: 11.5,
          color: GameConstants.pixelGold,
          fontWeight: FontWeight.w900,
          letterSpacing: 0.5,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
  }

  @override
  void update(double dt) {
    super.update(dt);
    _time += dt;
  }

  @override
  void render(Canvas canvas) {
    final center = Offset(size.x / 2, size.y / 2 + 8);
    final pulse = 1.0 + math.sin(_time * 4.2) * (isHighlighted ? 0.09 : 0.06);
    final outerW = (isHighlighted ? 114.0 : 102.0) * pulse;
    final outerH = (isHighlighted ? 52.0 : 46.0) * pulse;

    // 1. Bóng nền và vòng sáng năng lượng dưới chân cổng
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(center.dx, center.dy + 4),
        width: outerW + 10,
        height: outerH + 8,
      ),
      _shadowPaint,
    );

    _outerGlowPaint.color = GameConstants.pixelCyan.withValues(
      alpha: isHighlighted ? 0.34 : 0.20,
    );
    canvas.drawOval(
      Rect.fromCenter(center: center, width: outerW, height: outerH),
      _outerGlowPaint,
    );

    _innerGlowPaint.color =
        (isHighlighted ? GameConstants.pixelGold : GameConstants.pixelWhite)
            .withValues(alpha: isHighlighted ? 0.28 : 0.16);
    canvas.drawOval(
      Rect.fromCenter(
        center: center,
        width: outerW * 0.62,
        height: outerH * 0.58,
      ),
      _innerGlowPaint,
    );

    // 2. Viền 2 lớp sắc nét kiểu pixel
    _outerBorderPaint.color = isHighlighted
        ? GameConstants.pixelGold
        : GameConstants.pixelCyan.withValues(alpha: 0.92);
    canvas.drawOval(
      Rect.fromCenter(center: center, width: outerW, height: outerH),
      _outerBorderPaint,
    );

    _innerBorderPaint.color = GameConstants.pixelWhite.withValues(
      alpha: isHighlighted ? 0.85 : 0.55,
    );
    canvas.drawOval(
      Rect.fromCenter(
        center: center,
        width: outerW * 0.68,
        height: outerH * 0.64,
      ),
      _innerBorderPaint,
    );

    // 3. 4 hạt pixel vuông xoay quanh viền cổng cho sinh động
    for (int i = 0; i < 4; i++) {
      final angle = _time * 1.8 + (i * math.pi / 2);
      final sx = center.dx + math.cos(angle) * (outerW * 0.50);
      final sy = center.dy + math.sin(angle) * (outerH * 0.50);
      _sparkPaint.color = i.isEven
          ? GameConstants.pixelCyan
          : GameConstants.pixelGold;
      canvas.drawRect(
        Rect.fromCenter(center: Offset(sx, sy), width: 5, height: 5),
        _sparkPaint,
      );
    }

    // 4. Bảng tên cổng khung pixel nổi bật ở phía trên
    final tp = isHighlighted ? _activeLabel : _idleLabel;
    final bobY = isHighlighted ? math.sin(_time * 6.0) * 2.5 : 0.0;
    final plaqueW = tp.width + 18;
    final plaqueH = tp.height + 10;
    final plaqueRect = Rect.fromCenter(
      center: Offset(center.dx, -8 + bobY),
      width: plaqueW,
      height: plaqueH,
    );
    final plaqueRRect = RRect.fromRectAndRadius(
      plaqueRect,
      const Radius.circular(GameConstants.hudCornerRadius),
    );

    // Bóng cứng pixel lệch (2, 2)
    canvas.drawRRect(plaqueRRect.shift(const Offset(2, 2)), _plaqueShadowPaint);
    canvas.drawRRect(plaqueRRect, _plaqueBgPaint);
    _plaqueBorderPaint.color = isHighlighted
        ? GameConstants.pixelGold
        : GameConstants.pixelCyan;
    canvas.drawRRect(plaqueRRect, _plaqueBorderPaint);

    tp.paint(
      canvas,
      Offset(
        plaqueRect.left + (plaqueW - tp.width) / 2,
        plaqueRect.top + (plaqueH - tp.height) / 2,
      ),
    );
  }
}

/// Bục đồng đội đứng sẵn trong sảnh để người chơi đi tới và đổi nhân vật
class _HeroSpotComponent extends PositionComponent
    with HasGameReference<LobbyGame> {
  final PlayerClassInfo heroInfo;
  SpriteAnimationComponent? _animComponent;
  double _time = 0;
  bool isHighlighted = false;

  // Cache Paint và TextPainter để giảm tải vẽ mỗi khung hình
  final Paint _padShadowPaint = Paint()
    ..color = GameConstants.pixelShadowBlack.withValues(alpha: 0.42);
  final Paint _padFillPaint = Paint();
  final Paint _padBorderPaint = Paint()..style = PaintingStyle.stroke;
  final Paint _innerRingPaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.5;
  final Paint _dotPaint = Paint();
  final Paint _feetShadowPaint = Paint()
    ..color = GameConstants.pixelShadowBlack.withValues(alpha: 0.36);
  final Paint _labelBgPaint = Paint()..color = GameConstants.hudSurfaceColor;
  final Paint _labelShadowPaint = Paint()
    ..color = GameConstants.pixelShadowBlack;
  final Paint _labelBorderPaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.8;

  late final TextPainter _normalLabel;
  late final TextPainter _highlightLabel;

  _HeroSpotComponent({required this.heroInfo, required Vector2 position})
    : super(
        position: position,
        size: Vector2.all(LobbyGame.lobbyCharacterSize),
        anchor: Anchor.center,
        priority: position.y.round(),
      ) {
    _normalLabel = TextPainter(
      text: TextSpan(
        text: heroInfo.name,
        style: GameConstants.hudTextStyle(
          fontSize: 10.5,
          color: GameConstants.pixelWhite,
          fontWeight: FontWeight.w800,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();

    _highlightLabel = TextPainter(
      text: TextSpan(
        text: '▼ ĐỔI: ${heroInfo.name}',
        style: GameConstants.hudTextStyle(
          fontSize: 11.0,
          color: heroInfo.themeColor,
          fontWeight: FontWeight.w900,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
  }

  @override
  FutureOr<void> onLoad() async {
    await super.onLoad();
    final anims = await game._getOrLoadHeroAnimations(heroInfo);
    // Dùng .clone() để mỗi đồng đội có tiến độ nhịp thở idle độc lập
    _animComponent = SpriteAnimationComponent(
      animation: anims.idle.clone(),
      size: Vector2.all(LobbyGame.lobbyCharacterSize),
      anchor: Anchor.center,
      position: size / 2,
      paint: Paint()..filterQuality = FilterQuality.none,
    );
    add(_animComponent!);
  }

  @override
  void update(double dt) {
    super.update(dt);
    _time += dt;
    final isCurrentlyPlayed = game.selectedClass.type == heroInfo.type;
    if (_animComponent != null) {
      // Ẩn đồng đội ở bục nếu người chơi đang điều khiển chính nhân vật đó
      _animComponent!.opacity = isCurrentlyPlayed ? 0.0 : 1.0;
      _animComponent!.position.y = (size.y / 2) + math.sin(_time * 2.8) * 1.5;
    }
  }

  @override
  void render(Canvas canvas) {
    final isCurrentlyPlayed = game.selectedClass.type == heroInfo.type;
    final center = Offset(size.x / 2, size.y / 2);
    final padCenter = Offset(center.dx, size.y - 8);
    final pulse = isHighlighted ? (1.0 + math.sin(_time * 5.5) * 0.06) : 1.0;
    final padW = 64.0 * pulse;
    final padH = 26.0 * pulse;

    // 1. Bục đứng dạng vòng sáng pixel trên sàn
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(padCenter.dx, padCenter.dy + 3),
        width: padW + 6,
        height: padH + 4,
      ),
      _padShadowPaint,
    );

    if (isCurrentlyPlayed) {
      // Nếu đang chọn nhân vật này thì giữ bục tối nhẹ để biết vị trí cũ của họ
      _padFillPaint.color = GameConstants.pixelPanelDark.withValues(
        alpha: 0.45,
      );
      _padBorderPaint
        ..strokeWidth = 1.5
        ..color = GameConstants.pixelPanelBorder.withValues(alpha: 0.55);
    } else if (isHighlighted) {
      _padFillPaint.color = heroInfo.themeColor.withValues(alpha: 0.28);
      _padBorderPaint
        ..strokeWidth = 2.6
        ..color = heroInfo.themeColor;
    } else {
      _padFillPaint.color = GameConstants.pixelPanelDark.withValues(
        alpha: 0.72,
      );
      _padBorderPaint
        ..strokeWidth = 1.8
        ..color = heroInfo.themeColor.withValues(alpha: 0.72);
    }

    final padRect = Rect.fromCenter(
      center: padCenter,
      width: padW,
      height: padH,
    );
    canvas.drawOval(padRect, _padFillPaint);
    canvas.drawOval(padRect, _padBorderPaint);

    // Vòng sáng pixel bên trong & 4 chấm góc khi đứng gần đồng đội
    if (!isCurrentlyPlayed) {
      _innerRingPaint.color = heroInfo.themeColor.withValues(
        alpha: isHighlighted ? 0.85 : 0.35,
      );
      canvas.drawOval(
        Rect.fromCenter(
          center: padCenter,
          width: padW * 0.72,
          height: padH * 0.66,
        ),
        _innerRingPaint,
      );

      // Bóng đổ dưới chân đồng đội
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(center.dx, size.y - 7),
          width: size.x * 0.58,
          height: 11,
        ),
        _feetShadowPaint,
      );

      if (isHighlighted) {
        _dotPaint.color = GameConstants.pixelWhite;
        final rx = padW * 0.50;
        final ry = padH * 0.50;
        canvas.drawRect(
          Rect.fromCenter(
            center: Offset(padCenter.dx - rx, padCenter.dy),
            width: 4,
            height: 4,
          ),
          _dotPaint,
        );
        canvas.drawRect(
          Rect.fromCenter(
            center: Offset(padCenter.dx + rx, padCenter.dy),
            width: 4,
            height: 4,
          ),
          _dotPaint,
        );
        canvas.drawRect(
          Rect.fromCenter(
            center: Offset(padCenter.dx, padCenter.dy - ry),
            width: 4,
            height: 4,
          ),
          _dotPaint,
        );
        canvas.drawRect(
          Rect.fromCenter(
            center: Offset(padCenter.dx, padCenter.dy + ry),
            width: 4,
            height: 4,
          ),
          _dotPaint,
        );
      }

      // 2. Nhãn tên class khung pixel rõ ràng trên đầu đồng đội
      final tp = isHighlighted ? _highlightLabel : _normalLabel;
      final floatY = isHighlighted ? math.sin(_time * 6.0) * 2.0 : 0.0;
      final pillW = tp.width + 14;
      final pillH = tp.height + 7;
      final pillRect = Rect.fromCenter(
        center: Offset(center.dx, -10 + floatY),
        width: pillW,
        height: pillH,
      );
      final pillRRect = RRect.fromRectAndRadius(
        pillRect,
        const Radius.circular(GameConstants.hudBarCornerRadius + 1),
      );

      canvas.drawRRect(pillRRect.shift(const Offset(2, 2)), _labelShadowPaint);
      canvas.drawRRect(pillRRect, _labelBgPaint);
      _labelBorderPaint.color = isHighlighted
          ? heroInfo.themeColor
          : GameConstants.cardBorderColor;
      canvas.drawRRect(pillRRect, _labelBorderPaint);

      tp.paint(
        canvas,
        Offset(
          pillRect.left + (pillW - tp.width) / 2,
          pillRect.top + (pillH - tp.height) / 2,
        ),
      );
    }
  }
}

/// Nhân vật người chơi tự do di chuyển trong sảnh chờ (hỗ trợ strip 10 frame: idle 2f + walk 4f + dash 1f)
class LobbyPlayerComponent extends PositionComponent
    with HasGameReference<LobbyGame> {
  SpriteAnimationComponent? _bodyAnim;
  SpriteComponent? _weaponSprite;
  _LobbyCharacterAnimations? _currentAnims;
  _LobbyAnimState _animState = _LobbyAnimState.idle;

  final Vector2 _moveDir = Vector2.zero();
  Vector2 _facingDir = Vector2(1, 0);
  double _dashTimer = 0;
  double _walkTime = 0;

  final Paint _shadowPaint = Paint()
    ..color = GameConstants.pixelShadowBlack.withValues(alpha: 0.40);
  final Paint _dashAuraPaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 2.2
    ..color = GameConstants.pixelCyan.withValues(alpha: 0.85);

  LobbyPlayerComponent({required Vector2 position})
    : super(
        position: position,
        size: Vector2.all(LobbyGame.lobbyCharacterSize),
        anchor: Anchor.center,
        priority: position.y.round(),
      );

  final _honorAura = HonorAuraArt();
  double _auraTime = 0;
  @override
  FutureOr<void> onLoad() async {
    await super.onLoad();
    await reloadAppearance(game.selectedClass);
  }

  Future<void> reloadAppearance(PlayerClassInfo hero) async {
    final anims = await game._getOrLoadHeroAnimations(hero);
    final weaponImage = await game.images.load(hero.primaryWeapon.flamePath);
    _currentAnims = anims;

    final nextAnim = _animationForState(anims, _animState);
    if (_bodyAnim == null) {
      _bodyAnim = SpriteAnimationComponent(
        animation: nextAnim,
        size: size,
        anchor: Anchor.center,
        position: size / 2,
        paint: Paint()..filterQuality = FilterQuality.none,
      );
      add(_bodyAnim!);
    } else {
      _bodyAnim!.animation = nextAnim;
    }

    final weaponKind = hero.primaryWeapon.kind;
    final (longSide, gripX, gripY) = switch (weaponKind) {
      WeaponKind.pen => (48.0, 0.22, 0.72),
      WeaponKind.boba => (42.0, 0.40, 0.72),
      WeaponKind.usb => (36.0, 0.30, 0.65),
      _ => (42.0, 0.25, 0.72),
    };
    final srcW = weaponImage.width.toDouble();
    final srcH = weaponImage.height.toDouble();
    final scale = longSide / math.max(srcW, srcH);
    final weaponSize = Vector2(srcW * scale, srcH * scale);

    if (_weaponSprite == null) {
      _weaponSprite = SpriteComponent(
        sprite: Sprite(weaponImage),
        size: weaponSize,
        anchor: Anchor(gripX, gripY),
        position: Vector2(size.x * 0.5 + 8.0, size.y * 0.5 + 10.0),
        paint: Paint()..filterQuality = FilterQuality.none,
        priority: 11,
      );
      add(_weaponSprite!);
    } else {
      _weaponSprite!
        ..sprite = Sprite(weaponImage)
        ..size.setFrom(weaponSize)
        ..anchor = Anchor(gripX, gripY);
    }
  }

  SpriteAnimation _animationForState(
    _LobbyCharacterAnimations anims,
    _LobbyAnimState state,
  ) {
    switch (state) {
      case _LobbyAnimState.idle:
        return anims.idle;
      case _LobbyAnimState.walk:
        return anims.walk;
      case _LobbyAnimState.dash:
        return anims.dash;
    }
  }

  void setMoveDirection(Vector2 dir) {
    if (dir.length2 > 1.0) {
      _moveDir.setFrom(dir.normalized());
    } else {
      _moveDir.setFrom(dir);
    }
    if (_moveDir.length2 > 0.02) {
      _facingDir = _moveDir.normalized();
    }
  }

  void triggerQuickStepDash() {
    if (_dashTimer <= 0) {
      _dashTimer = 0.18;
      AudioSettingsService.instance.playDash();
    }
  }

  @override
  void render(Canvas canvas) {
    if (AdventureService.instance.honorEquipped) {
      _honorAura.draw(
        canvas,
        Offset(size.x * .5, size.y * .5),
        size.x,
        _auraTime,
      );
    }
    // Bóng đổ dưới chân nhân vật
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(size.x / 2, size.y - 7),
        width: size.x * 0.60,
        height: 12,
      ),
      _shadowPaint,
    );

    // Vòng năng lượng cyan quanh chân khi lướt nhanh trong sảnh
    if (_dashTimer > 0) {
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(size.x / 2, size.y - 7),
          width: size.x * 0.82,
          height: 18,
        ),
        _dashAuraPaint,
      );
    }
  }

  @override
  void update(double dt) {
    _auraTime += dt;
    super.update(dt);
    final speed = game.selectedClass.moveSpeed * 1.15;
    final bool isDashing = _dashTimer > 0;
    final bool isMoving = _moveDir.length2 > 0.001;

    if (isDashing) {
      _dashTimer -= dt;
      game.movePlayerWithCollision(position, _facingDir * speed * 2.6 * dt);
    } else if (isMoving) {
      game.movePlayerWithCollision(position, _moveDir * speed * dt);
      _walkTime += dt;
    }

    // Sắp xếp độ sâu theo trục Y để đi trước/sau đồng đội tự nhiên
    final nextPriority = position.y.round();
    if (priority != nextPriority) {
      priority = nextPriority;
    }

    // Chuyển trạng thái hoạt ảnh mượt giữa idle / walk / dash
    final nextState = isDashing
        ? _LobbyAnimState.dash
        : (isMoving ? _LobbyAnimState.walk : _LobbyAnimState.idle);
    if (nextState != _animState && _bodyAnim != null && _currentAnims != null) {
      _animState = nextState;
      _bodyAnim!.animation = _animationForState(_currentAnims!, nextState);
    }

    // Lật ngang nhân vật theo hướng quay trái/phải
    if (_bodyAnim != null && _facingDir.x.abs() > 0.05) {
      final flipX = _facingDir.x < 0 ? -1.0 : 1.0;
      if (_bodyAnim!.scale.x != flipX) {
        _bodyAnim!.scale.x = flipX;
      }
    }

    // Đồng bộ vị trí cầm vũ khí ngoài Sảnh giống hệt trong trận và luôn nằm trên lớp thân nhân vật
    if (_weaponSprite != null) {
      final faceSign = (_bodyAnim?.scale.x ?? 1.0) < 0 ? -1.0 : 1.0;
      final aimAngle = math.atan2(_facingDir.y, _facingDir.x);
      final walkBob = isMoving ? math.sin(_walkTime * 14.0) * 1.4 : 0.0;
      _weaponSprite!.position.setValues(
        size.x * 0.5 + faceSign * 10.0 + _facingDir.x * 4.5,
        size.y * 0.5 + 9.0 + _facingDir.y * 4.5 + walkBob,
      );
      _weaponSprite!.angle = aimAngle;
      if (_weaponSprite!.scale.y != faceSign) {
        _weaponSprite!.scale.y = faceSign;
      }
      if (_weaponSprite!.priority != 11) {
        _weaponSprite!.priority = 11;
      }
    }
  }
}

/// Thế giới Sảnh chờ tương tác (di chuyển tới chỗ đổi nhân vật & đi vào cổng chọn màn)
class LobbyGame extends FlameGame with KeyboardEvents {
  static const double roomWidth = 1280.0;
  static const double roomHeight = 690.0;

  /// Kích thước nhân vật và vũ khí cân đối với nền sảnh 1280x690
  static const double lobbyCharacterSize = 72.0;
  static const double lobbyWeaponSize = 38.0;

  static final Vector2 portalPosition = Vector2(640.0, 222.0);

  /// Vị trí NPC Trung tâm Hỗ trợ Sinh viên đứng bên trong quầy bên phải sảnh HUIT
  static final Vector2 shopNpcPosition = Vector2(1132.0, 368.0);

  /// Điểm đứng phía trước quầy Hỗ trợ Sinh viên (bên ngoài quầy) để giao dịch
  static final Vector2 shopCounterSpot = Vector2(1132.0, 504.0);

  /// Vùng tương tác phía trước quầy để người chơi đứng ngoài quầy vẫn gọi được NPC
  static const Rect shopCounterInteractRect = Rect.fromLTRB(
    955.0,
    460.0,
    1265.0,
    568.0,
  );

  /// Các vật cản thật trên nền sảnh (tường, cột, 6 bàn học bên trái, quầy & kệ sách bên phải)
  static const List<Rect> obstacles = [
    // Tường trên bên trái và cột trắng góc trái cổng
    Rect.fromLTRB(0.0, 0.0, 428.0, 200.0),
    // Hai cột đá nhỏ hai bên bục cổng
    Rect.fromLTRB(472.0, 120.0, 516.0, 206.0),
    Rect.fromLTRB(764.0, 120.0, 808.0, 206.0),
    // Tường trên bên phải, cột dọc và 3 tủ sách phía sau quầy
    Rect.fromLTRB(896.0, 0.0, 942.0, 326.0),
    Rect.fromLTRB(942.0, 0.0, 1280.0, 344.0),
    // Chậu cây, 2 ghế chờ bên trái quầy và toàn bộ quầy Hỗ trợ SV chữ L (chặn đi vào trong quầy)
    Rect.fromLTRB(942.0, 286.0, 1028.0, 476.0),
    Rect.fromLTRB(980.0, 344.0, 1280.0, 476.0),
    // Dãy bàn học sát mép trái
    Rect.fromLTRB(0.0, 260.0, 48.0, 544.0),
    // Cột bàn học thứ 2 (3 hàng)
    Rect.fromLTRB(84.0, 262.0, 174.0, 348.0),
    Rect.fromLTRB(84.0, 358.0, 174.0, 444.0),
    Rect.fromLTRB(84.0, 454.0, 174.0, 542.0),
    // Cột bàn học thứ 3 (3 hàng)
    Rect.fromLTRB(256.0, 262.0, 346.0, 348.0),
    Rect.fromLTRB(256.0, 358.0, 346.0, 444.0),
    Rect.fromLTRB(256.0, 454.0, 346.0, 542.0),
  ];

  static final Map<PlayerClassType, Vector2> heroSpotPositions = {
    PlayerClassType.it: Vector2(465.0, 415.0),
    PlayerClassType.food: Vector2(465.0, 555.0),
    PlayerClassType.eco: Vector2(820.0, 470.0),
  };

  /// Kiểm tra điểm chân nhân vật (x, footY) có chạm vật cản trong sảnh không
  bool isBlocked(double x, double footY, {double radius = 16.0}) {
    for (final rect in obstacles) {
      if (x > rect.left - radius &&
          x < rect.right + radius &&
          footY > rect.top - radius * 0.65 &&
          footY < rect.bottom + radius * 0.5) {
        return true;
      }
    }
    return false;
  }

  /// Di chuyển nhân vật trượt mượt theo từng trục X/Y để không đi xuyên tường, bàn, quầy
  void movePlayerWithCollision(Vector2 pos, Vector2 delta) {
    const double footOffsetY = 20.0;
    const double minX = 56.0;
    const double maxX = roomWidth - 56.0;
    const double minY = 198.0;
    const double maxY = roomHeight - 52.0;

    if (delta.x != 0) {
      final nextX = (pos.x + delta.x).clamp(minX, maxX).toDouble();
      if (!isBlocked(nextX, pos.y + footOffsetY)) {
        pos.x = nextX;
      }
    }
    if (delta.y != 0) {
      final nextY = (pos.y + delta.y).clamp(minY, maxY).toDouble();
      if (!isBlocked(pos.x, nextY + footOffsetY)) {
        pos.y = nextY;
      }
    }
  }

  PlayerClassInfo selectedClass;
  final VoidCallback? onPortalEntered;
  final VoidCallback? onShopNpcEntered;

  final ValueNotifier<LobbyInteractionTarget> nearbyInteractionNotifier =
      ValueNotifier(LobbyInteractionTarget.none);
  late final ValueNotifier<PlayerClassInfo> selectedClassNotifier;

  LobbyPlayerComponent? _player;
  LobbyPlayerComponent? get lobbyPlayer => _player;

  _PortalGateComponent? _portalGate;
  _ShopNpcComponent? _shopNpc;
  final List<_HeroSpotComponent> _heroSpots = [];
  final Map<PlayerClassType, _LobbyCharacterAnimations> _heroAnimCache = {};
  bool _portalLockUntilExit = false;

  final Set<LogicalKeyboardKey> _pressedKeys = {};
  final Vector2 _keyboardDir = Vector2.zero();

  LobbyGame({
    PlayerClassInfo? initialClass,
    this.onPortalEntered,
    this.onShopNpcEntered,
  }) : selectedClass = initialClass ?? PlayerClassInfo.availableClasses.first {
    selectedClassNotifier = ValueNotifier(selectedClass);
  }

  @override
  Color backgroundColor() => GameConstants.backgroundColor;

  /// Đọc strip sprite sheet 10 frame (idle 0..1, walk 2..5, dash 6) có fallback ảnh đơn
  Future<_LobbyCharacterAnimations> _getOrLoadHeroAnimations(
    PlayerClassInfo hero,
  ) async {
    final cached = _heroAnimCache[hero.type];
    if (cached != null) {
      return cached;
    }

    final sheetPath = hero.flameSpritePath.replaceFirst('.png', '_sheet.png');
    ui.Image image;
    try {
      image = await images.load(sheetPath);
    } catch (_) {
      images.clear(sheetPath);
      image = await images.load(hero.flameSpritePath);
    }

    final bundle = _slicePlayerAnims(image);
    _heroAnimCache[hero.type] = bundle;
    return bundle;
  }

  /// Cắt bộ animation nhân vật theo strip 10 frame mới (idle: 0..1, walk: 2..5, dash: 6)
  _LobbyCharacterAnimations _slicePlayerAnims(ui.Image sheet) {
    final cell = sheet.height.toDouble();
    if (sheet.width >= sheet.height * 10) {
      return _LobbyCharacterAnimations(
        idle: _sliceStrip(
          sheet,
          start: 0,
          count: 2,
          cell: cell,
          stepTime: 0.24,
        ),
        walk: _sliceStrip(
          sheet,
          start: 2,
          count: 4,
          cell: cell,
          stepTime: 0.12,
        ),
        dash: _sliceStrip(
          sheet,
          start: 6,
          count: 1,
          cell: cell,
          stepTime: 0.12,
        ),
      );
    }

    // Fallback an toàn nếu ảnh đơn 64x64 frame 0
    final singleAnim = _sliceStrip(
      sheet,
      start: 0,
      count: 1,
      cell: cell,
      stepTime: 0.24,
    );
    return _LobbyCharacterAnimations(
      idle: singleAnim,
      walk: singleAnim,
      dash: singleAnim,
    );
  }

  SpriteAnimation _sliceStrip(
    ui.Image sheet, {
    required int start,
    required int count,
    required double cell,
    required double stepTime,
  }) {
    final totalCols = (sheet.width ~/ cell.round()).clamp(1, 64);
    final sprites = List<Sprite>.generate(count, (i) {
      final col = (start + i) % totalCols;
      return Sprite(
        sheet,
        srcPosition: Vector2(col * cell, 0),
        srcSize: Vector2(cell, cell),
      );
    });
    return SpriteAnimation.spriteList(sprites, stepTime: stepTime, loop: true);
  }

  @override
  FutureOr<void> onLoad() async {
    await super.onLoad();

    // Nạp song song nền sảnh, vũ khí và sprite sheet của cả 3 nhân vật để khởi động nhanh
    await Future.wait([
      images.loadAll([
        GameConstants.lobbyFlameBgPath,
        for (final h in PlayerClassInfo.availableClasses)
          h.primaryWeapon.flamePath,
      ]),
      for (final hero in PlayerClassInfo.availableClasses)
        _getOrLoadHeroAnimations(hero),
    ]);

    world.add(_LobbyBackgroundComponent());

    final portalComp = _PortalGateComponent(position: portalPosition);
    _portalGate = portalComp;
    world.add(portalComp);

    final shopNpcComp = _ShopNpcComponent(position: shopNpcPosition);
    _shopNpc = shopNpcComp;
    world.add(shopNpcComp);

    for (final hero in PlayerClassInfo.availableClasses) {
      final pos = heroSpotPositions[hero.type] ?? Vector2(400, 450);
      final spot = _HeroSpotComponent(heroInfo: hero, position: pos);
      _heroSpots.add(spot);
      world.add(spot);
    }

    final playerComp = LobbyPlayerComponent(position: Vector2(640.0, 440.0));
    _player = playerComp;
    world.add(playerComp);

    camera.viewfinder.anchor = Anchor.center;
    _updateCameraFit();
  }

  @override
  void onGameResize(Vector2 size) {
    super.onGameResize(size);
    _updateCameraFit();
  }

  void _updateCameraFit() {
    if (size.x <= 0 || size.y <= 0) {
      return;
    }
    // Zoom hài hòa theo chiều cao màn hình và không bao giờ lộ viền đen ngoài ảnh sảnh chờ
    final zoomX = size.x / roomWidth;
    final zoomY = size.y / roomHeight;
    final responsiveZoom = (size.y / 380.0).clamp(0.92, 1.35);
    final desiredZoom = math.max(math.max(zoomX, zoomY), responsiveZoom);
    camera.viewfinder.zoom = desiredZoom;
    _clampCameraToPlayer();
  }

  void _clampCameraToPlayer() {
    final activePlayer = _player;
    final target = activePlayer?.position ?? Vector2(640, 380);
    final zoom = camera.viewfinder.zoom;
    if (size.x <= 0 || size.y <= 0 || zoom <= 0) {
      camera.viewfinder.position = target;
      return;
    }
    final halfViewW = (size.x / zoom) / 2;
    final halfViewH = (size.y / zoom) / 2;
    final minX = math.min(halfViewW, roomWidth / 2);
    final maxX = math.max(roomWidth - halfViewW, roomWidth / 2);
    final minY = math.min(halfViewH, roomHeight / 2);
    final maxY = math.max(roomHeight - halfViewH, roomHeight / 2);

    camera.viewfinder.position = Vector2(
      target.x.clamp(minX, maxX),
      target.y.clamp(minY, maxY),
    );
  }

  void setMoveDirection(Vector2 direction) {
    _player?.setMoveDirection(direction);
  }

  /// Tương tác với đối tượng gần nhất (Đổi nhân vật, Vào cổng; không đứng cạnh ai thì lướt nhẹ)
  void interactOrStep() {
    final target = nearbyInteractionNotifier.value;
    if (target.isPortal) {
      AudioSettingsService.instance.playUiClick();
      onPortalEntered?.call();
    } else if (target.isShopNpc) {
      AudioSettingsService.instance.playUiClick();
      onShopNpcEntered?.call();
    } else if (target.hero != null) {
      selectHero(target.hero!);
    } else {
      _player?.triggerQuickStepDash();
    }
  }

  Future<void> selectHero(PlayerClassInfo hero) async {
    if (selectedClass.type == hero.type) {
      return;
    }
    selectedClass = hero;
    selectedClassNotifier.value = hero;
    AudioSettingsService.instance.playUiClick();
    await _player?.reloadAppearance(hero);
  }

  /// Đặt lại khóa kích hoạt cổng sau khi người chơi đóng bản đồ chọn màn
  void clearPortalTriggerCooldown() {
    _portalLockUntilExit = true;
  }

  @override
  void update(double dt) {
    super.update(dt);
    final activePlayer = _player;
    if (activePlayer == null || !activePlayer.isMounted) {
      return;
    }

    _clampCameraToPlayer();

    // Kiểm tra khoảng cách tới cổng dịch chuyển chính
    final distToPortal = activePlayer.position.distanceTo(portalPosition);
    if (distToPortal > 68.0) {
      _portalLockUntilExit = false;
    }

    final nearPortal = distToPortal <= 88.0;
    _portalGate?.isHighlighted = nearPortal;

    LobbyInteractionTarget nextTarget = LobbyInteractionTarget.none;

    if (nearPortal) {
      nextTarget = LobbyInteractionTarget.portal;
      // Bước thẳng vào lõi cổng sẽ tự động mở bản đồ chọn màn 1-1 -> 1-4
      if (distToPortal <= 44.0 && !_portalLockUntilExit) {
        _portalLockUntilExit = true;
        onPortalEntered?.call();
      }
    }

    // Kiểm tra người chơi đã tới phía trước quầy Trung tâm Hỗ trợ Sinh viên chưa
    final nearShopNpc = shopCounterInteractRect.contains(
      Offset(activePlayer.position.x, activePlayer.position.y),
    );
    _shopNpc?.isHighlighted = nearShopNpc;
    if (nearShopNpc && !nextTarget.isPortal) {
      nextTarget = LobbyInteractionTarget.shopNpc;
    }

    // Tìm đồng đội gần nhất trong phạm vi tương tác để đổi nhân vật
    _HeroSpotComponent? closestSpot;
    double closestDist = 84.0;
    for (final spot in _heroSpots) {
      spot.isHighlighted = false;
      final isOtherHero = spot.heroInfo.type != selectedClass.type;
      if (!isOtherHero) {
        continue;
      }
      final dist = activePlayer.position.distanceTo(spot.position);
      if (dist <= closestDist) {
        closestDist = dist;
        closestSpot = spot;
      }
    }

    if (closestSpot != null) {
      closestSpot.isHighlighted = true;
      if (!nextTarget.isPortal && !nextTarget.isShopNpc) {
        nextTarget = LobbyInteractionTarget.hero(closestSpot.heroInfo);
      }
    }

    final current = nearbyInteractionNotifier.value;
    if (current.isPortal != nextTarget.isPortal ||
        current.isShopNpc != nextTarget.isShopNpc ||
        current.hero?.type != nextTarget.hero?.type) {
      nearbyInteractionNotifier.value = nextTarget;
    }
  }

  @override
  KeyEventResult onKeyEvent(
    KeyEvent event,
    Set<LogicalKeyboardKey> keysPressed,
  ) {
    final key = event.logicalKey;
    final isMove =
        key == LogicalKeyboardKey.keyW ||
        key == LogicalKeyboardKey.keyA ||
        key == LogicalKeyboardKey.keyS ||
        key == LogicalKeyboardKey.keyD ||
        key == LogicalKeyboardKey.arrowUp ||
        key == LogicalKeyboardKey.arrowDown ||
        key == LogicalKeyboardKey.arrowLeft ||
        key == LogicalKeyboardKey.arrowRight;

    if (isMove) {
      if (event is KeyDownEvent || event is KeyRepeatEvent) {
        _pressedKeys.add(key);
      } else if (event is KeyUpEvent) {
        _pressedKeys.remove(key);
      }
      double dx = 0;
      double dy = 0;
      if (_pressedKeys.contains(LogicalKeyboardKey.keyA) ||
          _pressedKeys.contains(LogicalKeyboardKey.arrowLeft)) {
        dx -= 1;
      }
      if (_pressedKeys.contains(LogicalKeyboardKey.keyD) ||
          _pressedKeys.contains(LogicalKeyboardKey.arrowRight)) {
        dx += 1;
      }
      if (_pressedKeys.contains(LogicalKeyboardKey.keyW) ||
          _pressedKeys.contains(LogicalKeyboardKey.arrowUp)) {
        dy -= 1;
      }
      if (_pressedKeys.contains(LogicalKeyboardKey.keyS) ||
          _pressedKeys.contains(LogicalKeyboardKey.arrowDown)) {
        dy += 1;
      }
      _keyboardDir.setValues(dx, dy);
      setMoveDirection(_keyboardDir);
    }

    if ((key == LogicalKeyboardKey.space || key == LogicalKeyboardKey.keyE) &&
        event is KeyDownEvent) {
      interactOrStep();
    }
    return KeyEventResult.handled;
  }

  @override
  void onRemove() {
    nearbyInteractionNotifier.dispose();
    selectedClassNotifier.dispose();
    _heroAnimCache.clear();
    super.onRemove();
  }
}

/// NPC Trung tâm Hỗ trợ Sinh viên đứng tại quầy bên phải trong Sảnh chờ HUIT.
class _ShopNpcComponent extends PositionComponent
    with HasGameReference<LobbyGame> {
  bool isHighlighted = false;
  SpriteAnimationComponent? _npcAnim;
  final Paint _shadowPaint = Paint()
    ..color = GameConstants.pixelShadowBlack.withValues(alpha: 0.42);
  final Paint _ringPaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 2.5
    ..color = GameConstants.pixelGold;

  final Paint _plaqueBgPaint = Paint()..color = GameConstants.hudSurfaceColor;
  final Paint _plaqueBorderPaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.8;
  late final TextPainter _labelPainter;

  _ShopNpcComponent({required super.position})
    : super(
        size: Vector2.all(LobbyGame.lobbyCharacterSize),
        anchor: Anchor.center,
        priority: 368,
      ) {
    _labelPainter = TextPainter(
      text: TextSpan(
        text: 'HỖ TRỢ SV',
        style: GameConstants.hudTextStyle(
          fontSize: 10.0,
          color: GameConstants.pixelGold,
          fontWeight: FontWeight.w900,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
  }

  @override
  FutureOr<void> onLoad() async {
    await super.onLoad();
    try {
      final sheet = await game.images.load('player/npc_advisor_sheet.png');
      final cell = sheet.height.toDouble();
      final anim = SpriteAnimation.spriteList(
        [
          Sprite(
            sheet,
            srcPosition: Vector2.zero(),
            srcSize: Vector2(cell, cell),
          ),
          Sprite(
            sheet,
            srcPosition: Vector2(cell, 0),
            srcSize: Vector2(cell, cell),
          ),
        ],
        stepTime: 0.42,
        loop: true,
      );
      _npcAnim = SpriteAnimationComponent(
        animation: anim,
        size: size,
        anchor: Anchor.center,
        position: Vector2(size.x * 0.5, size.y * 0.5),
        paint: Paint()..filterQuality = FilterQuality.none,
      );
      add(_npcAnim!);
    } catch (_) {}
  }

  @override
  void render(Canvas canvas) {
    canvas.drawOval(
      Rect.fromLTWH(size.x * 0.16, size.y - 12, size.x * 0.68, 12),
      _shadowPaint,
    );
    if (isHighlighted) {
      canvas.drawOval(
        Rect.fromLTWH(size.x * 0.08, size.y - 16, size.x * 0.84, 18),
        _ringPaint,
      );
    }
    // Bảng tên quầy nhỏ phía trên đầu NPC
    final plaqueW = _labelPainter.width + 12;
    final plaqueH = _labelPainter.height + 6;
    final plaqueRect = Rect.fromCenter(
      center: Offset(size.x * 0.5, -6),
      width: plaqueW,
      height: plaqueH,
    );
    final rrect = RRect.fromRectAndRadius(
      plaqueRect,
      const Radius.circular(GameConstants.hudCornerRadius),
    );
    canvas.drawRRect(rrect, _plaqueBgPaint);
    _plaqueBorderPaint.color = isHighlighted
        ? GameConstants.pixelGold
        : GameConstants.pixelCyan;
    canvas.drawRRect(rrect, _plaqueBorderPaint);
    _labelPainter.paint(
      canvas,
      Offset(
        plaqueRect.left + (plaqueW - _labelPainter.width) / 2,
        plaqueRect.top + (plaqueH - _labelPainter.height) / 2,
      ),
    );
  }
}
