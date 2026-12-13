import 'dart:async';
import 'dart:math' as math;

import 'package:flame/collisions.dart';
import 'package:flame/components.dart';
import 'package:flutter/material.dart';

import '../constants.dart';
import 'honor_aura.dart';
import '../game/huit_game.dart';
import '../models/player_class.dart';
import '../models/progression.dart';
import '../models/run_features.dart';
import '../models/weapon_config.dart';
import '../services/audio_settings_service.dart';
import '../utils/pixel_sprite_cache.dart';
import 'boss_component.dart';
import 'bullet_component.dart';
import 'enemy_component.dart';
import 'item_component.dart';

/// Bóng mờ sau lưng khi người chơi kích hoạt Dash:
/// Dùng sprite phủ xanh cyan dựng sẵn + 1 Paint tái sử dụng.
class _DashAfterimageComponent extends PositionComponent {
  final Sprite sprite;
  final bool flipX;
  double _life = 0.22;
  static const double _maxLife = 0.22;

  final Paint _ghostPaint = Paint()..filterQuality = FilterQuality.none;

  _DashAfterimageComponent({
    required super.position,
    required this.sprite,
    required this.flipX,
  }) : super(
         size: Vector2.all(GameConstants.playerSize),
         anchor: Anchor.center,
         priority: 8,
       );

  @override
  void render(Canvas canvas) {
    final alpha = ((_life / _maxLife).clamp(0.0, 1.0) * 0.45 * 255).round();
    _ghostPaint.color = Color.fromARGB(alpha, 255, 255, 255);
    canvas.save();
    if (flipX) {
      canvas.translate(size.x * 0.5, size.y * 0.5);
      canvas.scale(-1.0, 1.0);
      canvas.translate(-size.x * 0.5, -size.y * 0.5);
    }
    sprite.render(canvas, size: size, overridePaint: _ghostPaint);
    canvas.restore();
  }

  @override
  void update(double dt) {
    super.update(dt);
    _life -= dt;
    if (_life <= 0) {
      removeFromParent();
    }
  }
}

enum _PlayerAnimState { idle, walk, dash, shoot, hit, death }

/// Bàn tay pixel ôm chặt báng vũ khí; cùng transform 360° với vũ khí, không sinh Effect.
class _WeaponHandComponent extends PositionComponent {
  bool visible = true;
  static final Paint _outline = Paint()..color = GameConstants.pixelInk;
  static final Paint _sleeve = Paint()..color = const Color(0xFF354564);
  static final Paint _skin = Paint()..color = const Color(0xFFE7B28D);

  _WeaponHandComponent() : super(size: Vector2(8, 7), anchor: Anchor.center);

  @override
  void render(Canvas canvas) {
    if (!visible) return;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(0, 0, 8, 7),
        const Radius.circular(2),
      ),
      _outline,
    );
    canvas.drawRect(const Rect.fromLTWH(1.2, 1.4, 2.6, 4.2), _sleeve);
    canvas.drawRect(const Rect.fromLTWH(3.8, 1.4, 3.0, 4.2), _skin);
  }
}

/// Nhân vật dùng sprite sheet 10 frame đã cache; chân, thân và tay/vũ khí có
/// nhịp riêng để vừa di chuyển vừa ngắm bắn theo phong cách top-down.
/// và hệ thống 5 vũ khí Strategy riêng (Bút bi, Laptop laser 0.4s, USB nảy tường, Trà sữa hồi máu, Giáo trình cận chiến).
class PlayerComponent extends PositionComponent
    with CollisionCallbacks, HasGameReference<HuitDeadlineGame> {
  final PlayerClassInfo classInfo;
  final HeroStats initialStats;

  SpriteAnimationComponent? _bodyAnim;
  ActorAnimationBundle? _anims;
  _PlayerAnimState _currentAnimState = _PlayerAnimState.idle;
  SpriteComponent? _heldWeapon;
  _WeaponHandComponent? _gripHand;
  _WeaponHandComponent? _supportHand;
  Sprite? _playerRawSprite;
  final List<Sprite> _weaponSprites = [];

  final Vector2 _moveDirection = Vector2.zero();
  final Vector2 _surfaceVelocity = Vector2.zero();
  final Vector2 _facingDirection = Vector2(1, 0);
  final Vector2 _aimDirection = Vector2.zero();
  bool _hasManualAim = false;
  bool _isShooting = false;

  // Vector tạm tái sử dụng cho auto-aim & di chuyển (0 allocation mỗi frame)
  final Vector2 _activeDir = Vector2(1, 0);
  final Vector2 _weaponMuzzle = Vector2.zero();
  final Vector2 _actionAimDirection = Vector2(1, 0);
  final Vector2 _dashDirection = Vector2(1, 0);

  // Bộ đệm mục tiêu auto-aim làm mới mỗi 0.15s
  double _autoAimTimer = 0.0;
  double _lifestealCooldown = 0;
  EnemyComponent? _cachedEnemyTarget;
  BossComponent? _cachedBossTarget;

  double _fireTimer = 0;
  double _weaponActionTime = 0;
  double _muzzleFlashTimer = 0.0;
  final Paint _muzzleOuterPaint = Paint();
  final Paint _muzzleInnerPaint = Paint()..color = GameConstants.pixelWhite;
  double _weaponActionDuration = 0.14;
  double _weaponKick = 5;
  double _muzzleFractionY = 0.5;
  double _walkPhase = 0;
  double _moveBlend = 0;
  double _equipTime = 0;
  double _faceSign = 1;
  double _actionFaceSign = 1;
  double weaponChargeTimer = 0.0; // Dùng cho Laptop giữ nạp 0.4s
  double currentHp;
  double maxHp;
  double currentBrainpower;
  double maxBrainpower;
  double _lastPublishedBrainpower = -1.0;
  int shieldCount = 0;
  final _honorAura = HonorAuraArt();
  final List<RunUpgrade> _preparedBuffs;
  static const int maxShieldCount = 2;
  RunUpgrade? _runUpgrade;
  RunUpgrade? get runUpgrade => _runUpgrade;
  final Set<RunUpgrade> _upgrades = {};
  bool hasUpgrade(RunUpgrade upgrade) =>
      _upgrades.contains(upgrade) || _preparedBuffs.contains(upgrade);
  int get upgradeCount => _upgrades.length;
  bool get hasInkStorm =>
      hasUpgrade(RunUpgrade.splitShot) && hasUpgrade(RunUpgrade.ricochet);
  bool get hasStudyCircle =>
      hasUpgrade(RunUpgrade.orbit) && hasUpgrade(RunUpgrade.brainpower);
  bool get hasRapidNotes =>
      hasUpgrade(RunUpgrade.splitShot) && hasUpgrade(RunUpgrade.focus);
  String comboPreview(RunUpgrade upgrade) {
    if ((upgrade == RunUpgrade.brainpower && hasUpgrade(RunUpgrade.orbit)) ||
        (upgrade == RunUpgrade.orbit && hasUpgrade(RunUpgrade.brainpower))) {
      return 'Vòng ôn tập: 3 sách, hồi 1 CX mỗi nhịp';
    }
    if ((upgrade == RunUpgrade.splitShot && hasUpgrade(RunUpgrade.focus)) ||
        (upgrade == RunUpgrade.focus && hasUpgrade(RunUpgrade.splitShot))) {
      return 'Ghi chép thần tốc: bắn đạn nhanh hơn 10%';
    }
    if ((upgrade == RunUpgrade.splitShot && hasUpgrade(RunUpgrade.ricochet)) ||
        (upgrade == RunUpgrade.ricochet && hasUpgrade(RunUpgrade.splitShot))) {
      return 'Mưa mực: tia phụ cũng nảy';
    }
    return '';
  }

  String get comboSummary => [
    if (hasInkStorm) 'Mưa mực',
    if (hasStudyCircle) 'Vòng ôn tập',
    if (hasRapidNotes) 'Ghi chép thần tốc',
  ].join(' • ');
  double classSkillCooldownRemaining = 0;
  double _skillGuardTimer = 0;
  double _lastSkillCooldown = -1;
  double get damageMultiplier =>
      initialStats.damageMultiplier *
      game.session.outgoingDamage *
      (_upgrades.contains(RunUpgrade.focus) ? 1.15 : 1.0);
  double get moveSpeed =>
      initialStats.moveSpeed *
      (_upgrades.contains(RunUpgrade.agility) ? 1.08 : 1.0) *
      game.session.movementScale;
  double get dashCooldownTotal => initialStats.dashCooldown;

  bool applyRunUpgrade(RunUpgrade upgrade, {bool ignoreLimit = false}) {
    if ((!ignoreLimit && _upgrades.length >= HuitDeadlineGame.maxRunUpgrades) ||
        hasUpgrade(upgrade) ||
        game.isGameOver ||
        game.isVictory) {
      return false;
    }
    _upgrades.add(upgrade);
    _runUpgrade = upgrade;
    game.runUpgradesNotifier.value = List.unmodifiable(_upgrades);
    game.selectedUpgradeNotifier.value = upgrade;
    if (upgrade == RunUpgrade.vitality) {
      maxHp += 20;
      currentHp = math.min(maxHp, currentHp + 20);
    }
    if (upgrade == RunUpgrade.brainpower) {
      maxBrainpower += 20;
      currentBrainpower = maxBrainpower;
    }
    game.dashCooldownTotalNotifier.value = dashCooldownTotal;
    _syncHud();
    game.session.onUpgradeChanged();
    return true;
  }

  /// Dùng cho chế độ Test Buff: bật hoặc tắt bất kỳ thẻ buff nào ngay lập tức
  bool toggleRunUpgrade(RunUpgrade upgrade) {
    if (hasUpgrade(upgrade)) {
      _upgrades.remove(upgrade);
      if (upgrade == RunUpgrade.vitality) {
        maxHp = math.max(1.0, maxHp - 20);
        currentHp = math.min(currentHp, maxHp);
      }
      if (upgrade == RunUpgrade.brainpower) {
        maxBrainpower = math.max(10.0, maxBrainpower - 20);
        currentBrainpower = math.min(currentBrainpower, maxBrainpower);
      }
      _runUpgrade = _upgrades.isEmpty ? null : _upgrades.last;
      game.runUpgradesNotifier.value = List.unmodifiable(_upgrades);
      game.selectedUpgradeNotifier.value = _runUpgrade;
      _syncHud();
      game.session.onUpgradeChanged();
      return false;
    }
    return applyRunUpgrade(upgrade, ignoreLimit: true);
  }

  bool evolved(WeaponKind kind) => game.session.evolved(kind);

  int activeWeaponIndex = 0;
  // Mỗi lớp dùng duy nhất 1 vũ khí đặc trưng.
  WeaponConfig get activeWeapon => classInfo.primaryWeapon;

  // Dash state (8s cooldown)
  double dashCooldownRemaining = 0;
  double _lastPublishedDashCooldown = -1.0;
  double _dashTimer = 0;
  double _afterimageTimer = 0;

  // Buff & Invincibility & Hit animation timers
  double _invincibleTimer = 0;
  double _hitAnimTimer = 0;
  double _coffeeBuffTimer = 0;
  double _lastPublishedCoffeeBuff = -1.0;
  double _healFlashTimer = 0;
  double _shieldFlashTimer = 0;
  double _blinkTime = 0;

  // Paint & tọa độ bóng chân tái sử dụng
  static final Paint _spritePaintTemplate = Paint()
    ..filterQuality = FilterQuality.none;
  static final Paint _coffeeAuraPaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 2.6
    ..color = GameConstants.hudGoldColor.withValues(alpha: 0.88);
  static final Paint _coffeeSparkPaint = Paint()
    ..color = GameConstants.hudGoldColor;
  static final Paint _healRingPaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 2.6;
  static final Paint _honorPaint = Paint()
    ..color = const Color(0x99FFD54F)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 2;
  static final Paint _shieldFillPaint = Paint()
    ..color = GameConstants.pixelCyan.withValues(alpha: 0.24);
  static final Paint _shieldStrokePaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 3.0
    ..color = GameConstants.pixelCyan.withValues(alpha: 0.95);
  static final Paint _shieldInnerPaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.5
    ..color = GameConstants.pixelWhite.withValues(alpha: 0.72);
  static final Paint _shieldOrbPaint = Paint()..color = GameConstants.pixelCyan;
  static final Paint _shieldOrbCorePaint = Paint()
    ..color = GameConstants.pixelWhite;

  final Vector2 _shadowPos = Vector2.zero();
  final Vector2 _shadowSize = Vector2.zero();

  PlayerComponent({
    required this.classInfo,
    required super.position,
    MatchLoadout loadout = const MatchLoadout(),
  }) : initialStats = loadout.statsFor(classInfo),
       maxHp = loadout.statsFor(classInfo).maxHp,
       currentHp = loadout.statsFor(classInfo).maxHp,
       _preparedBuffs = List.unmodifiable(loadout.buffs),
       maxBrainpower = loadout.statsFor(classInfo).maxBrainpower,
       currentBrainpower = loadout.statsFor(classInfo).maxBrainpower,
       super(
         size: Vector2.all(GameConstants.playerSize),
         anchor: Anchor.center,
         priority: 10,
       ) {
    _shadowSize.setValues(size.x * 0.72, 12.0);
    _shadowPos.setValues((size.x - _shadowSize.x) * 0.5, size.y - 9.0);
  }

  bool get isDashing => _dashTimer > 0;
  bool get isInvincible => _invincibleTimer > 0 || isDashing;
  bool get hasClassShield => _skillGuardTimer > 0;

  bool triggerClassSkill() {
    final skill = classInfo.skill;
    if (!isMounted ||
        game.paused ||
        game.isPausedByUi ||
        game.isChoosingDecision ||
        game.isGameOver ||
        game.isVictory ||
        classSkillCooldownRemaining > 0.001 ||
        currentBrainpower < skill.cost) {
      return false;
    }
    if (!game.combatFields.activateSkill(skill)) return false;
    currentBrainpower -= skill.cost;
    classSkillCooldownRemaining = skill.cooldown;
    if (skill == ClassSkill.eco) _skillGuardTimer = skill.duration;
    _syncHud();
    return true;
  }

  /// Chỉ đạn chính chưa nảy được hút máu, tối đa 2 HP mỗi 0,5 giây.
  void healFromProjectile(double amount) {
    if (amount <= 0 ||
        _lifestealCooldown > 0.0001 ||
        currentHp >= maxHp ||
        game.isGameOver ||
        game.isVictory) {
      return;
    }
    heal(math.min(amount, GameConstants.maxLifestealPerHit));
    _lifestealCooldown = GameConstants.lifestealInterval;
  }

  void restoreBrainpower(double amount) {
    if (amount <= 0 || game.isGameOver || game.isVictory) return;
    currentBrainpower = math.min(maxBrainpower, currentBrainpower + amount);
    _publishBrainpower();
  }

  bool get _locksAttackPose =>
      _weaponActionTime > 0 &&
      (activeWeapon.kind == WeaponKind.textbook ||
          activeWeapon.kind == WeaponKind.usb);

  /// Điểm đầu nòng trong world, tái sử dụng vector cho các Strategy.
  Vector2 get weaponMuzzlePosition {
    final held = _heldWeapon;
    if (held == null) {
      _weaponMuzzle.setFrom(position);
    } else {
      final cosA = math.cos(held.angle);
      final sinA = math.sin(held.angle);
      final tipX = held.size.x * (1 - held.anchor.x);
      final tipY =
          held.size.y * (_muzzleFractionY - held.anchor.y) * held.scale.y;
      _weaponMuzzle.setValues(
        position.x - size.x * 0.5 + held.position.x + cosA * tipX - sinA * tipY,
        position.y - size.y * 0.5 + held.position.y + sinA * tipX + cosA * tipY,
      );
    }
    return _weaponMuzzle;
  }

  @override
  FutureOr<void> onLoad() async {
    await super.onLoad();

    final playerImage = await game.images.load(classInfo.flameSpritePath);
    _playerRawSprite = Sprite(playerImage);
    _anims = await game.spriteCache.buildPlayerAnimations(
      images: game.images,
      baseFlamePath: classInfo.flameSpritePath,
    );

    _bodyAnim = SpriteAnimationComponent(
      animation: _anims!.idle,
      size: size,
      anchor: const Anchor(0.5, 0.9),
      position: Vector2(size.x * 0.5, size.y * 0.9),
      paint: Paint()..filterQuality = FilterQuality.none,
    );
    add(_bodyAnim!);

    // Nạp sẵn sprite toàn bộ vũ khí trong loadout để đổi vũ khí tức thời
    _weaponSprites.clear();
    for (final weapon in classInfo.weaponConfigs) {
      try {
        final wImg = await game.images.load(weapon.flamePath);
        _weaponSprites.add(Sprite(wImg));
      } catch (_) {
        game.images.clear(weapon.flamePath);
        final fallbackImg = await game.images.load(GameConstants.weaponPenPath);
        _weaponSprites.add(Sprite(fallbackImg));
      }
    }

    _heldWeapon = SpriteComponent(
      sprite: _weaponSprites.isNotEmpty ? _weaponSprites.first : null,
      size: Vector2.all(GameConstants.weaponSize),
      anchor: const Anchor(0.25, 0.6),
      position: Vector2(size.x * 0.5 + 14, size.y * 0.5 + 7),
      paint: Paint()..filterQuality = FilterQuality.none,
      priority: 1,
    );
    add(_heldWeapon!);
    _gripHand = _WeaponHandComponent();
    _supportHand = _WeaponHandComponent();
    _heldWeapon!.addAll([_gripHand!, _supportHand!]);
    _configureHeldWeapon();
    _updateWeaponPose(0);

    add(
      CircleHitbox(
        isSolid: true, // Nhận cả viên đạn nằm hoàn toàn bên trong hitbox.
        radius: (size.x * GameConstants.hitboxRatio) * 0.5,
        anchor: Anchor.center,
        position: Vector2(size.x * 0.5, size.y * 0.5),
      )..collisionType = CollisionType.active,
    );

    game.dashCooldownTotalNotifier.value = dashCooldownTotal;
    currentBrainpower = maxBrainpower;
    _syncHud();
  }

  @override
  void onMount() {
    super.onMount();
    game.onPlayerReady();
  }

  Map<String, dynamic> temporaryState() => {
    'coffee': _coffeeBuffTimer,
    'guard': _skillGuardTimer,
    'invincible': _invincibleTimer,
    'lifestealCd': _lifestealCooldown,
    'fireCd': _fireTimer,
    'charge': weaponChargeTimer,
    'dashTime': _dashTimer,
    'dashX': _dashDirection.x,
    'dashY': _dashDirection.y,
    'surfaceX': _surfaceVelocity.x,
    'surfaceY': _surfaceVelocity.y,
    'faceX': _facingDirection.x,
    'faceY': _facingDirection.y,
  };

  void restoreState(RunCheckpoint cp) {
    currentHp = cp.number('hp', maxHp).clamp(1, maxHp);
    currentBrainpower = cp
        .number('mana', maxBrainpower)
        .clamp(0, maxBrainpower);
    shieldCount = cp.number('shield').toInt().clamp(0, maxShieldCount);
    dashCooldownRemaining = cp.number('dashCd').clamp(0, dashCooldownTotal);
    classSkillCooldownRemaining = cp
        .number('skillCd')
        .clamp(0, classInfo.skill.cooldown);
    position.setValues(cp.number('x', 640), cp.number('y', 640));
    _clampWithinArena();
    game.arena.resolve(this, position.x, position.y, 16);
    final maxWeaponIndex = math.max(0, _weaponSprites.length - 1);
    activeWeaponIndex = cp.number('weapon').toInt().clamp(0, maxWeaponIndex);
    if (_weaponSprites.isNotEmpty) {
      _heldWeapon?.sprite = _weaponSprites[activeWeaponIndex];
    }
    game.activeWeaponIndexNotifier.value = activeWeaponIndex;
    _configureHeldWeapon();
    _updateWeaponPose(0);
    final temp = cp.data['temporary'] is Map
        ? Map<String, dynamic>.from(cp.data['temporary'])
        : <String, dynamic>{};
    _coffeeBuffTimer = temp.number('coffee').clamp(0, 6);
    _skillGuardTimer = temp.number('guard').clamp(0, classInfo.skill.duration);
    _invincibleTimer = temp.number('invincible').clamp(0, 1);
    _lifestealCooldown = temp.number('lifestealCd');
    _fireTimer = temp.number('fireCd');
    weaponChargeTimer = temp.number('charge');
    _dashTimer = temp.number('dashTime');
    _dashDirection.setValues(temp.number('dashX'), temp.number('dashY'));
    _surfaceVelocity.setValues(
      temp.number('surfaceX'),
      temp.number('surfaceY'),
    );
    _facingDirection.setValues(temp.number('faceX', 1), temp.number('faceY'));
    _updateWeaponPose(0);
    _syncHud();
    _publishDashCooldown(force: true);
  }

  void _setAnimState(_PlayerAnimState next) {
    if (_currentAnimState == next || _bodyAnim == null || _anims == null) {
      return;
    }
    _currentAnimState = next;
    _bodyAnim!.playing = next != _PlayerAnimState.walk;
    switch (next) {
      case _PlayerAnimState.idle:
        _bodyAnim!.animation = _anims!.idle;
        break;
      case _PlayerAnimState.walk:
        _bodyAnim!.animation = _anims!.walk;
        break;
      case _PlayerAnimState.dash:
        // Phát hoạt ảnh lao người khi Dash (dự phòng walk nếu thiếu)
        _bodyAnim!.animation = _anims!.dash ?? _anims!.walk;
        break;
      case _PlayerAnimState.shoot:
        // Phát 2 frame tư thế bắn (frame 10: Aim, frame 11: Recoil)
        _bodyAnim!.animation = _anims!.shoot ?? _anims!.idle;
        _bodyAnim!.playing = false;
        break;
      case _PlayerAnimState.hit:
        _bodyAnim!.animation = _anims!.hit;
        break;
      case _PlayerAnimState.death:
        _bodyAnim!.animation = _anims!.death;
        break;
    }
  }

  void setMoveDirection(Vector2 direction) {
    _moveDirection.setFrom(direction);
    final lenSq = _moveDirection.length2;
    if (lenSq > 1.0) {
      _moveDirection.normalize();
    }
    if (lenSq > 0.01) {
      _facingDirection.setFrom(_moveDirection);
      _facingDirection.normalize();
    }
  }

  void setShooting(bool active, {Vector2? aimDirection}) {
    final justStarted = active && !_isShooting;
    _isShooting = active;
    if (!active) {
      weaponChargeTimer = 0.0;
    }
    if (justStarted) {
      _autoAimTimer = 0.0;
    }
    if (aimDirection != null && aimDirection.length2 > 0.01) {
      _aimDirection.setFrom(aimDirection);
      _aimDirection.normalize();
      _hasManualAim = true;
      _facingDirection.setFrom(_aimDirection);
    } else if (!active) {
      _hasManualAim = false;
    }
  }

  /// Kích hoạt kỹ năng Dash (lướt nhanh + miễn nhiễm sát thương thoáng qua, hồi chiêu 8s)
  bool triggerDash() {
    if (!isMounted ||
        game.isGameOver ||
        game.isVictory ||
        dashCooldownRemaining > 0 ||
        _dashTimer > 0) {
      return false;
    }

    if (_moveDirection.length2 > 0.04) {
      _dashDirection.setFrom(_moveDirection);
    } else if (_hasManualAim) {
      _dashDirection.setFrom(_aimDirection);
    } else {
      _dashDirection.setFrom(_facingDirection);
    }
    if (_dashDirection.length2 > 0.0001) {
      _dashDirection.normalize();
    } else {
      _dashDirection.setValues(1, 0);
    }

    _dashTimer = GameConstants.dashDurationSeconds;
    dashCooldownRemaining = dashCooldownTotal;
    _afterimageTimer = 0;
    if (_hitAnimTimer <= 0) {
      _setAnimState(_PlayerAnimState.dash);
    }
    AudioSettingsService.instance.playDash();
    _publishDashCooldown(force: true);
    return true;
  }

  /// Đổi giữa vũ khí chính (Slot 1) và vũ khí phụ (Slot 2)
  Future<void> switchWeapon() async {
    final loadout = classInfo.weaponConfigs;
    if (loadout.length < 2) {
      return;
    }
    activeWeaponIndex = (activeWeaponIndex + 1) % loadout.length;
    weaponChargeTimer = 0.0;
    _weaponActionTime = 0;
    game.activeWeaponIndexNotifier.value = activeWeaponIndex;

    if (_heldWeapon != null) {
      if (activeWeaponIndex < _weaponSprites.length) {
        _heldWeapon!.sprite = _weaponSprites[activeWeaponIndex];
      } else {
        final image = await game.images.load(activeWeapon.flamePath);
        _heldWeapon!.sprite = Sprite(image);
      }
    }
    _fireTimer = math.min(_fireTimer, 0.08);
    _configureHeldWeapon();
    _equipTime = 0.12;
    _updateWeaponPose(0);
  }

  /// Hồi máu cho người chơi (dùng khi nhặt Mì gói hoặc bắn trúng bằng Trà sữa)
  void heal(double amount) {
    if (amount <= 0 || game.isGameOver || currentHp >= maxHp) {
      return;
    }
    currentHp = math.min(maxHp, currentHp + amount);
    game.playerHpNotifier.value = currentHp;
  }

  void collectItem(DropItemType type) {
    AudioSettingsService.instance.playPickup();
    switch (type) {
      case DropItemType.noodle:
        currentHp = math.min(maxHp, currentHp + 24.0);
        _healFlashTimer = 0.55;
        game.spawnHitParticles(
          x: position.x,
          y: position.y - 6,
          color: GameConstants.pixelEmerald,
          count: 8,
          speed: 75.0,
          size: 5.5,
          life: 0.48,
          isBubble: true,
        );
        break;
      case DropItemType.coffee:
        _coffeeBuffTimer = 6.0;
        currentBrainpower = math.min(
          maxBrainpower,
          currentBrainpower + maxBrainpower * 0.35,
        );
        game.spawnHitParticles(
          x: position.x,
          y: position.y - 4,
          color: GameConstants.hudGoldColor,
          count: 10,
          speed: 105.0,
          size: 4.5,
          life: 0.42,
        );
        break;
      case DropItemType.shield:
        shieldCount = math.min(maxShieldCount, shieldCount + 1);
        _shieldFlashTimer = 0.45;
        game.spawnHitParticles(
          x: position.x,
          y: position.y,
          color: GameConstants.pixelCyan,
          count: 12,
          speed: 115.0,
          size: 5.0,
          life: 0.42,
          isBubble: true,
        );
        break;
      case DropItemType.coin:
        game.addCoinsAndScore(coins: 10, scoreBonus: 50);
        game.spawnHitParticles(
          x: position.x,
          y: position.y - 6,
          color: GameConstants.hudGoldColor,
          count: 5,
          speed: 80.0,
          size: 3.8,
          life: 0.30,
        );
        break;
      case DropItemType.trainingPoint:
        game.addTrainingPoints(1);
        game.spawnHitParticles(
          x: position.x,
          y: position.y - 6,
          color: GameConstants.pixelCyan,
          count: 8,
          speed: 95.0,
          size: 4.5,
          life: 0.38,
        );
        break;
    }
    _syncHud();
  }

  void takeDamage(double amount) {
    if (isInvincible ||
        hasClassShield ||
        game.isGameOver ||
        game.isVictory ||
        game.isChoosingDecision ||
        game.isBossCinematicActive) {
      return;
    }

    if (shieldCount > 0) {
      shieldCount--;
      _invincibleTimer = 0.75;
      _hitAnimTimer = 0.10;
      _setAnimState(_PlayerAnimState.hit);
      _syncHud();
      return;
    }

    amount *= game.session.incomingDamage;
    game.session.recordHpLoss(math.min(currentHp, amount));
    currentHp = math.max(0.0, currentHp - amount);
    if (game.isBossPhase && !game.isAwaitingReturnPortal && amount > 0) {
      game.session.bossLostHp = true;
    }
    _invincibleTimer = 0.9;
    _hitAnimTimer = 0.12;
    AudioSettingsService.instance.playPlayerHurt();
    _setAnimState(
      currentHp <= 0 ? _PlayerAnimState.death : _PlayerAnimState.hit,
    );
    _syncHud();
    game.triggerScreenShake(intensity: 5.5, duration: 0.16);

    if (currentHp <= 0) {
      _heldWeapon?.opacity = 0;
      _gripHand?.visible = false;
      _supportHand?.visible = false;
      game.triggerGameOver();
    }
  }

  @override
  void onCollision(Set<Vector2> intersectionPoints, PositionComponent other) {
    super.onCollision(intersectionPoints, other);
    if (game.isGameOver || game.isVictory) {
      return;
    }

    if (other is ItemComponent && !other.isCollected) {
      collectItem(other.type);
      other.markCollected();
      return;
    }

    if (isInvincible) {
      return;
    }

    if (other is EnemyComponent && !other.isDead && !other.isVanishing) {
      takeDamage(other.contactDamage);
    } else if (other is BossComponent &&
        !other.isDead &&
        !game.isBossCinematicActive) {
      takeDamage(other.contactDamage);
    } else if (other is BulletComponent &&
        other.isEnemyBullet &&
        !other.isConsumed) {
      takeDamage(other.damage);
      other.consume();
    }
  }

  @override
  void render(Canvas canvas) {
    final half = size.x * 0.5;
    final center = Offset(half, half);

    final shadow = game.sharedShadowSprite;
    if (shadow != null) {
      shadow.render(
        canvas,
        position: _shadowPos,
        size: _shadowSize,
        overridePaint: _spritePaintTemplate,
      );
    }

    if (_coffeeBuffTimer > 0) {
      final pulse = 1.0 + math.sin(_blinkTime * 10.0) * 0.04;
      final r = size.x * 0.60 * pulse;
      canvas.drawCircle(center, r, _coffeeAuraPaint);
      for (int i = 0; i < 3; i++) {
        final a = _blinkTime * 5.2 + i * (math.pi * 2 / 3);
        canvas.drawCircle(
          Offset(center.dx + math.cos(a) * r, center.dy + math.sin(a) * r),
          3.2,
          _coffeeSparkPaint,
        );
      }
    }

    if (_healFlashTimer > 0) {
      final progress = 1.0 - (_healFlashTimer / 0.55).clamp(0.0, 1.0);
      _healRingPaint.color = GameConstants.pixelEmerald.withValues(
        alpha: (1.0 - progress) * 0.9,
      );
      canvas.drawCircle(center, size.x * (0.45 + progress * 0.45), _healRingPaint);
    }

    if (game.session.service.honorEquipped) {
      _honorAura.draw(canvas, center, size.x, _blinkTime);
    }
    if (evolved(activeWeapon.kind)) {
      final m = weaponMuzzlePosition;
      canvas.drawCircle(
        Offset(center.dx + m.x - position.x, center.dy + m.y - position.y),
        7,
        _honorPaint,
      );
    }
    if (_muzzleFlashTimer > 0 && _currentAnimState != _PlayerAnimState.shoot) {
      final m = weaponMuzzlePosition;
      final mx = center.dx + m.x - position.x;
      final my = center.dy + m.y - position.y;
      final ratio = (_muzzleFlashTimer / 0.075).clamp(0.0, 1.0);
      _muzzleOuterPaint.color = classInfo.themeColor.withValues(
        alpha: 0.92 * ratio,
      );
      final rOuter = 9.0 + 7.0 * ratio;
      final rInner = 4.0 + 3.0 * ratio;
      // Vẽ chớp nòng hình ngôi sao 4 cánh sắc nét kiểu Soul Knight
      canvas.save();
      canvas.translate(mx, my);
      canvas.rotate(math.atan2(_activeDir.y, _activeDir.x));
      final star = Path()
        ..moveTo(rOuter * 1.45, 0)
        ..lineTo(rInner * 0.45, rInner * 0.45)
        ..lineTo(0, rOuter * 0.9)
        ..lineTo(-rInner * 0.45, rInner * 0.45)
        ..lineTo(-rOuter * 0.65, 0)
        ..lineTo(-rInner * 0.45, -rInner * 0.45)
        ..lineTo(0, -rOuter * 0.9)
        ..lineTo(rInner * 0.45, -rInner * 0.45)
        ..close();
      canvas.drawPath(star, _muzzleOuterPaint);
      canvas.drawCircle(Offset.zero, rInner * 0.9, _muzzleInnerPaint);
      canvas.restore();
    }
    if (shieldCount > 0) {
      final pulse = 1.0 + math.sin(_blinkTime * 6.5) * 0.035;
      final burst = _shieldFlashTimer > 0 ? (_shieldFlashTimer / 0.45) * 6.0 : 0.0;
      final r = size.x * 0.70 * pulse + burst;
      canvas.drawCircle(center, r, _shieldFillPaint);
      canvas.drawCircle(center, r, _shieldStrokePaint);
      canvas.drawCircle(center, r - 4.0, _shieldInnerPaint);
      // Hạt năng lượng xoay quanh vòng khiên (1 hạt = 1 lớp, 2 hạt = 2 lớp)
      for (int i = 0; i < shieldCount; i++) {
        final a = _blinkTime * 3.4 + i * math.pi;
        final ox = center.dx + math.cos(a) * r;
        final oy = center.dy + math.sin(a) * r;
        canvas.drawCircle(Offset(ox, oy), 5.2, _shieldOrbPaint);
        canvas.drawCircle(Offset(ox, oy), 2.4, _shieldOrbCorePaint);
      }
    }
  }

  @override
  void update(double dt) {
    super.update(dt);
    if (game.isGameOver || game.isVictory) {
      return;
    }

    _lifestealCooldown = math.max(0, _lifestealCooldown - dt);
    _blinkTime += dt;
    classSkillCooldownRemaining = math.max(0, classSkillCooldownRemaining - dt);
    _skillGuardTimer = math.max(0, _skillGuardTimer - dt);
    _publishClassSkill();

    if (dashCooldownRemaining > 0) {
      dashCooldownRemaining = math.max(0.0, dashCooldownRemaining - dt);
      _publishDashCooldown();
    }

    // Phản xạ sinh viên: tự hồi 2 HP mỗi giây
    if (hasUpgrade(RunUpgrade.reflex) && currentHp < maxHp) {
      final beforeHp = currentHp.ceil();
      currentHp = math.min(maxHp, currentHp + 2.0 * dt);
      if (currentHp.ceil() != beforeHp) {
        _syncHud();
      }
    }

    if (_hitAnimTimer > 0) {
      _hitAnimTimer = math.max(0.0, _hitAnimTimer - dt);
    }

    if (_invincibleTimer > 0) {
      _invincibleTimer = math.max(0.0, _invincibleTimer - dt);
      final blinkVisible = ((_blinkTime * 16).floor() % 2 == 0);
      _bodyAnim?.opacity = blinkVisible ? 1.0 : 0.35;
    } else if (_bodyAnim != null && _bodyAnim!.opacity != 1.0) {
      _bodyAnim!.opacity = 1.0;
    }

    if (_coffeeBuffTimer > 0) {
      _coffeeBuffTimer = math.max(0.0, _coffeeBuffTimer - dt);
      _publishCoffeeBuff();
    }
    if (_healFlashTimer > 0) {
      _healFlashTimer = math.max(0.0, _healFlashTimer - dt);
    }
    if (_shieldFlashTimer > 0) {
      _shieldFlashTimer = math.max(0.0, _shieldFlashTimer - dt);
    }

    // 1. Chân chạy theo tốc độ di chuyển, độc lập với hướng ngắm của thân.
    final oldX = position.x, oldY = position.y;
    final coffeeSpeedBoost = _coffeeBuffTimer > 0 ? 1.25 : 1.0;
    if (_hitAnimTimer <= 0) {
      if (isDashing) {
        _setAnimState(_PlayerAnimState.dash);
      } else if (_weaponActionTime > 0.01 && _anims?.shoot != null) {
        _setAnimState(_PlayerAnimState.shoot);
      } else if (_moveDirection.length2 > 0.001) {
        _setAnimState(_PlayerAnimState.walk);
      } else {
        _setAnimState(_PlayerAnimState.idle);
      }
    }

    if (_dashTimer > 0) {
      _dashTimer -= dt;
      final dashStep =
          moveSpeed * GameConstants.dashSpeedMultiplier * coffeeSpeedBoost * dt;
      position.x += _dashDirection.x * dashStep;
      position.y += _dashDirection.y * dashStep;

      _afterimageTimer -= dt;
      final ghostSprite = game.playerDashGhostSprite ?? _playerRawSprite;
      if (_afterimageTimer <= 0 && ghostSprite != null) {
        _afterimageTimer = 0.045;
        game.world.add(
          _DashAfterimageComponent(
            position: position.clone(),
            sprite: ghostSprite,
            flipX: (_bodyAnim?.scale.x ?? 1.0) < 0,
          ),
        );
      }
    } else {
      final speed = moveSpeed * coffeeSpeedBoost;
      if (game.arena.slipperyAt(position.x, position.y)) {
        final blend = 1 - math.exp(-dt * 4.5);
        _surfaceVelocity.x +=
            (_moveDirection.x * speed - _surfaceVelocity.x) * blend;
        _surfaceVelocity.y +=
            (_moveDirection.y * speed - _surfaceVelocity.y) * blend;
      } else {
        _surfaceVelocity.setValues(
          _moveDirection.x * speed,
          _moveDirection.y * speed,
        );
      }
      position.x += _surfaceVelocity.x * dt;
      position.y += _surfaceVelocity.y * dt;
    }
    game.arena.resolve(this, oldX, oldY, 16);

    _clampWithinArena();

    // 2. Auto-aim làm mới mỗi 0.15s trên danh sách game.enemies đã cache
    _updateActiveAimDirection(dt);

    // Giữ hướng khi ngắm gần trục dọc để thân/tay không lật trái phải liên tục.
    final facingX = isDashing && _dashDirection.x.abs() > 0.05
        ? _dashDirection.x
        : _activeDir.x;
    if (_locksAttackPose && !isDashing) {
      _faceSign = _actionFaceSign;
    } else if (facingX.abs() > 0.15) {
      _faceSign = facingX < 0 ? -1 : 1;
    }

    final walking = _moveDirection.length2 > 0.001 && !isDashing;
    final strideSpeed = walking
        ? _moveDirection.length * moveSpeed * coffeeSpeedBoost / 185
        : 0.0;
    _moveBlend +=
        ((walking ? 1.0 : 0.0) - _moveBlend) * (1 - math.exp(-dt * 18));
    if (walking) {
      _walkPhase =
          (_walkPhase + dt * strideSpeed * math.pi * 2 / 0.48) % (math.pi * 2);
      if (_currentAnimState == _PlayerAnimState.walk) {
        final ticker = _bodyAnim?.animationTicker;
        if (ticker != null) {
          ticker.currentIndex =
              ((_walkPhase / (math.pi * 2)) *
                      ticker.spriteAnimation.frames.length)
                  .floor();
        }
      }
    }

    // Hồi phục Chất Xám (Mana) đều đặn 1 điểm/giây
    if (currentBrainpower < maxBrainpower) {
      currentBrainpower = math.min(
        maxBrainpower,
        currentBrainpower + classInfo.brainpowerRegen * dt,
      );
      _publishBrainpower();
    }

    // 3. Khai hỏa theo Strategy của vũ khí riêng (kiểm tra đủ Chất Xám)
    if (_fireTimer > 0) {
      _fireTimer -= dt;
    }

    _updateWeaponPose(dt);
    final weapon = activeWeapon;
    final hasEnoughBrainpower =
        currentBrainpower >=
        weapon.brainpowerCost *
            (weapon.kind == WeaponKind.laptop && evolved(WeaponKind.laptop)
                ? 1.25
                : 1);
    final fired = weapon.strategy.updateAndTryFire(
      player: this,
      game: game,
      config: weapon,
      aimDir: _activeDir,
      isShooting: _isShooting,
      canFireNow: _fireTimer <= 0 && hasEnoughBrainpower,
      dt: dt,
    );
    if (fired) {
      _actionAimDirection.setFrom(_activeDir);
      // Cà phê có thể cho phát kế tiếp tới trước khi động tác ném cũ kết thúc.
      if (!isDashing && _activeDir.x.abs() > 0.15) {
        _faceSign = _activeDir.x < 0 ? -1 : 1;
      }
      _actionFaceSign = _faceSign;
      _weaponActionTime = _weaponActionDuration;
      if (weapon.brainpowerCost > 0) {
        currentBrainpower = math.max(
          0.0,
          currentBrainpower -
              weapon.brainpowerCost *
                  (weapon.kind == WeaponKind.laptop &&
                          evolved(WeaponKind.laptop)
                      ? 1.25
                      : 1),
        );
        _publishBrainpower(force: true);
      }
      final rateMult = _coffeeBuffTimer > 0 ? 0.72 : 1.0;
      final projectile =
          weapon.kind != WeaponKind.laptop &&
          weapon.kind != WeaponKind.textbook;
      _fireTimer =
          weapon.fireCooldown *
          rateMult *
          (projectile && hasRapidNotes ? 0.9 : 1);
    }
    if (fired) {
      _muzzleFlashTimer = 0.075;
      _updateWeaponPose(0);
    }
  }

  /// Cấu hình điểm cầm theo hình từng món, chỉ chạy khi nạp/đổi vũ khí.
  void refreshEvolutionLook() {
    _configureHeldWeapon();
    _updateWeaponPose(0);
  }

  void _configureHeldWeapon() {
    final held = _heldWeapon;
    if (held == null || held.sprite == null) return;
    final (
      longSide,
      gripX,
      gripY,
      twoHanded,
      duration,
      kick,
      muzzleY,
    ) = switch (activeWeapon.kind) {
      WeaponKind.pen => (42.0, 0.22, 0.72, true, 0.16, 8.5, 0.46),
      WeaponKind.laptop => (42.0, 0.25, 0.76, true, 0.20, 8.0, 0.40),
      WeaponKind.boba => (36.0, 0.40, 0.72, true, 0.18, 7.5, 0.60),
      WeaponKind.usb => (32.0, 0.30, 0.65, false, 0.24, 3.0, 0.50),
      WeaponKind.textbook => (36.0, 0.28, 0.70, false, 0.26, 0.0, 0.50),
    };
    final source = held.sprite!.srcSize;
    final evolution = WeaponEvolution.values
        .where((e) => e.weapon == activeWeapon.kind && evolved(e.weapon))
        .firstOrNull;
    final scale =
        longSide *
        (evolution == null ? 1 : 1.12) /
        math.max(source.x, source.y);
    held.paint.colorFilter = evolution == null
        ? null
        : ColorFilter.mode(
            evolution.color.withValues(alpha: .24),
            BlendMode.srcATop,
          );
    held.size.setValues(source.x * scale, source.y * scale);
    held.anchor = Anchor(gripX, gripY);
    _gripHand?.position.setValues(held.size.x * gripX, held.size.y * gripY);
    _supportHand?.position.setValues(held.size.x * 0.66, held.size.y * 0.68);
    _weaponActionDuration = duration;
    _weaponKick = kick;
    _muzzleFractionY = muzzleY;
  }

  /// Chỉ cập nhật transform trên thân, vũ khí và hai bàn tay đã tạo sẵn.
  /// Bóng/hitbox giữ nguyên; không tạo ảnh, Effect hay Vector2 trong mỗi frame.
  void _updateWeaponPose(double dt) {
    final held = _heldWeapon;
    if (held == null) return;
    _weaponActionTime = math.max(0, _weaponActionTime - dt);
    _muzzleFlashTimer = math.max(0, _muzzleFlashTimer - dt);
    _equipTime = math.max(0, _equipTime - dt);
    final kind = activeWeapon.kind;
    // Giữ hướng trong một nhát vung/ném; đổi mục tiêu không bẻ tay giữa chừng.
    final poseDir = _locksAttackPose ? _actionAimDirection : _activeDir;
    final remaining = _weaponActionTime / _weaponActionDuration;
    final progress = 1 - remaining;
    // Đồng bộ 2 frame bắn của nhân vật: 0..0.42 Aim/Wind-up (frame 10), 0.42..1 Recoil (frame 11)
    if (_currentAnimState == _PlayerAnimState.shoot) {
      final ticker = _bodyAnim?.animationTicker;
      if (ticker != null && _bodyAnim?.animation != null) {
        final frameCount = _bodyAnim!.animation!.frames.length;
        ticker.currentIndex = (progress < 0.42 ? 0 : 1).clamp(
          0,
          frameCount - 1,
        );
      }
    }
    double swing = 0;
    double reach = 0;
    if (remaining > 0 && kind == WeaponKind.textbook) {
      // Vung nhanh qua mục tiêu, rồi thu tay lại; đảo cung khi quay trái.
      if (progress < 0.6) {
        final pull = 1 - progress / 0.6;
        swing = (-0.9 + 1.9 * (1 - pull * pull)) * _faceSign;
      } else {
        final settle = (1 - progress) / 0.4;
        swing = settle * settle * _faceSign;
      }
      reach = math.sin(progress * math.pi) * 9;
    } else if (remaining > 0 && kind == WeaponKind.usb) {
      reach = math.sin(progress * math.pi) * 7;
      swing = -math.sin(progress * math.pi * 2) * 0.4 * _faceSign;
    }
    // Đẩy lùi ngay ở thời điểm khai hỏa, trả nòng nhanh bằng đường cong bậc ba.
    final recoil = remaining * remaining * remaining * _weaponKick;
    final stride = math.sin(_walkPhase);
    final step = math.cos(_walkPhase * 2);
    final bob = -(1 - step) * 1.25 * _moveBlend;
    final breath = math.sin(_blinkTime * 3.0) * (1 - _moveBlend);
    final charge = activeWeapon.chargeDuration > 0
        ? (weaponChargeTimer / activeWeapon.chargeDuration).clamp(0.0, 1.0)
        : 0.0;
    // Đặt cụm vũ khí ở tay trước nhân vật, luôn vẽ trên lớp thân để không bị thân đè trùng
    final arm = 4.5 + reach - recoil - charge * 2;
    final muzzleKickAngle =
        (kind == WeaponKind.pen || kind == WeaponKind.boba)
        ? -remaining * remaining * 0.22 * _faceSign
        : 0.0;
    held.position.setValues(
      size.x * 0.5 + _faceSign * 10 + poseDir.x * arm,
      size.y * 0.5 +
          9 +
          poseDir.y * arm +
          bob * 0.65 +
          breath * 0.35 +
          _equipTime / 0.12 * 5,
    );
    held.angle =
        math.atan2(poseDir.y, poseDir.x) +
        swing +
        muzzleKickAngle +
        math.sin(_blinkTime * 55) * charge * 0.015;
    held.scale.y = _faceSign;
    if (held.priority != 2) held.priority = 2;
    // Bỏ 2 bàn tay rời để nhân vật không bị 4 cánh tay; khi bắn hiện 2 frame cầm vũ khí trực tiếp trên tay
    final opacity = _bodyAnim?.opacity ?? 1;
    final hideDetachedWeapon =
        _currentAnimState == _PlayerAnimState.shoot ||
        (kind == WeaponKind.usb && remaining > 0.55);
    held.opacity = hideDetachedWeapon ? 0 : opacity;
    _gripHand?.visible = false;
    _supportHand?.visible = false;
    final shotSquash = remaining * remaining * 0.075;
    final squash = step * _moveBlend * 0.018;
    _bodyAnim?.scale.setValues(
      _faceSign * (1 - squash * 0.5 - breath * 0.004 + shotSquash),
      1 + squash + breath * 0.008 - shotSquash * 0.7,
    );
    _bodyAnim?.angle = isDashing
        ? _dashDirection.x * 0.12
        : -_moveDirection.x * _moveBlend * 0.055 +
              stride * _moveBlend * 0.018 -
              _faceSign * remaining * remaining * 0.08;
    _bodyAnim?.position.setValues(
      size.x * 0.5 - _activeDir.x * recoil * 0.12,
      size.y * 0.9 + bob - _activeDir.y * recoil * 0.12,
    );
  }

  /// Làm mới mục tiêu gần nhất mỗi 0.15s bằng khoảng cách bình phương
  void _updateActiveAimDirection(double dt) {
    if (_hasManualAim) {
      _activeDir.setFrom(_aimDirection);
      return;
    }
    const maxAimRange = GameConstants.bulletMaxDistance + 40.0;
    const maxAimRangeSq = maxAimRange * maxAimRange;

    final enemyInvalid =
        _cachedEnemyTarget != null &&
        (_cachedEnemyTarget!.isDead ||
            _cachedEnemyTarget!.isVanishing ||
            !_cachedEnemyTarget!.isMounted);
    final bossInvalid =
        _cachedBossTarget != null &&
        (_cachedBossTarget!.isDead || !_cachedBossTarget!.isMounted);
    if (enemyInvalid) {
      _cachedEnemyTarget = null;
    }
    if (bossInvalid) {
      _cachedBossTarget = null;
    }

    _autoAimTimer -= dt;
    if (_autoAimTimer <= 0.0 ||
        (_cachedEnemyTarget == null &&
            _cachedBossTarget == null &&
            _isShooting)) {
      _autoAimTimer = GameConstants.autoAimRefreshInterval;
      _selectNearestCachedTarget(maxAimRangeSq);
    }

    double? targetX;
    double? targetY;
    final lockedEnemy = _cachedEnemyTarget;
    final lockedBoss = _cachedBossTarget;
    if (lockedEnemy != null) {
      final dx = lockedEnemy.position.x - position.x;
      final dy = lockedEnemy.position.y - position.y;
      if (dx * dx + dy * dy <= maxAimRangeSq) {
        targetX = lockedEnemy.position.x;
        targetY = lockedEnemy.position.y;
      } else {
        _cachedEnemyTarget = null;
      }
    } else if (lockedBoss != null) {
      final target = lockedBoss.aimTarget;
      final dx = target.x - position.x;
      final dy = target.y - position.y;
      if (dx * dx + dy * dy <= maxAimRangeSq) {
        targetX = target.x;
        targetY = target.y;
      } else {
        _cachedBossTarget = null;
      }
    }

    if (targetX != null && targetY != null) {
      _activeDir.setValues(targetX - position.x, targetY - position.y);
      if (_activeDir.length2 > 0.0001) {
        _activeDir.normalize();
        return;
      }
    }

    if (_hasManualAim) {
      _activeDir.setFrom(_aimDirection);
    } else {
      _activeDir.setFrom(_facingDirection);
    }
    if (_activeDir.length2 > 0.0001) {
      _activeDir.normalize();
    } else {
      _activeDir.setValues(1, 0);
    }
  }

  void _selectNearestCachedTarget(double maxAimRangeSq) {
    double bestDistSq = maxAimRangeSq;
    EnemyComponent? bestEnemy;
    BossComponent? bestBoss;

    final px = position.x;
    final py = position.y;
    final enemies = game.enemies;
    for (int i = 0; i < enemies.length; i++) {
      final enemy = enemies[i];
      if (!enemy.isMounted || enemy.isDead || enemy.isVanishing) {
        continue;
      }
      final dx = enemy.position.x - px;
      final dy = enemy.position.y - py;
      final dSq = dx * dx + dy * dy;
      if (dSq < bestDistSq &&
          !game.arena.blocksShot(px, py, enemy.position.x, enemy.position.y)) {
        bestDistSq = dSq;
        bestEnemy = enemy;
      }
    }

    final boss = game.boss;
    if (boss != null && boss.isMounted && !boss.isDead) {
      final target = boss.aimTarget;
      final dx = target.x - px;
      final dy = target.y - py;
      final dSq = dx * dx + dy * dy;
      if (dSq < bestDistSq &&
          !game.arena.blocksShot(px, py, target.x, target.y)) {
        bestEnemy = null;
        bestBoss = boss;
      }
    }

    _cachedEnemyTarget = bestEnemy;
    _cachedBossTarget = bestBoss;
  }

  void _clampWithinArena() {
    final halfSize = size.x * 0.5;
    final minBound = GameConstants.arenaPlayableMargin + halfSize;
    final maxBoundX =
        GameConstants.arenaWidth - GameConstants.arenaPlayableMargin - halfSize;
    final maxBoundY =
        GameConstants.arenaHeight -
        GameConstants.arenaPlayableMargin -
        halfSize;
    position.x = position.x.clamp(minBound, maxBoundX);
    position.y = position.y.clamp(minBound, maxBoundY);
  }

  void _publishDashCooldown({bool force = false}) {
    final double quantized = dashCooldownRemaining <= 0.001
        ? 0.0
        : ((dashCooldownRemaining * 10.0).ceil() / 10.0);
    if (force || quantized != _lastPublishedDashCooldown) {
      _lastPublishedDashCooldown = quantized;
      game.dashCooldownNotifier.value = quantized;
    }
  }

  void _publishBrainpower({bool force = false}) {
    final quantized = (currentBrainpower * 2.0).floor() / 2.0;
    if (force || quantized != _lastPublishedBrainpower) {
      _lastPublishedBrainpower = quantized;
      game.playerBrainpowerNotifier.value = currentBrainpower;
      game.playerMaxBrainpowerNotifier.value = maxBrainpower;
    }
    _publishClassSkill();
  }

  void _publishClassSkill() {
    final quantized = classSkillCooldownRemaining <= 0.001
        ? 0.0
        : (classSkillCooldownRemaining * 10).ceil() / 10;
    if (quantized != _lastSkillCooldown) {
      _lastSkillCooldown = quantized;
      game.classSkillCooldownNotifier.value = quantized;
    }
    game.classSkillAvailableNotifier.value =
        classSkillCooldownRemaining <= 0.001 &&
        currentBrainpower >= classInfo.skill.cost;
  }

  void _publishCoffeeBuff({bool force = false}) {
    final quantized = _coffeeBuffTimer <= 0.0
        ? 0.0
        : (_coffeeBuffTimer * 10.0).ceilToDouble() / 10.0;
    if (force || quantized != _lastPublishedCoffeeBuff) {
      _lastPublishedCoffeeBuff = quantized;
      game.coffeeBuffRemainingNotifier.value = quantized;
    }
  }

  void _syncHud() {
    game.playerHpNotifier.value = currentHp;
    game.playerMaxHpNotifier.value = maxHp;
    _publishBrainpower(force: true);
    game.shieldCountNotifier.value = shieldCount;
    _publishCoffeeBuff(force: true);
    _publishDashCooldown(force: true);
    game.activeWeaponIndexNotifier.value = activeWeaponIndex;
  }
}
