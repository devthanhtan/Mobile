import 'dart:math' as math;

import 'package:flame/components.dart';
import 'package:flutter/material.dart';

import '../components/player_component.dart';
import 'run_features.dart';
import '../constants.dart';
import '../game/huit_game.dart';
import '../services/audio_settings_service.dart';
import 'weapon_info.dart';
import 'player_class.dart';

/// Phân loại 5 vũ khí đặc trưng của sinh viên HUIT
enum WeaponKind {
  pen, // Bút bi: bắn nhanh, đạn mực 3 frame + vệt xanh ngắn, muzzle flash nhỏ
  laptop, // Laptop: giữ nạp 0.4s bắn tia laser xuyên mọi quái trên đường thẳng + giật nhẹ camera
  usb, // USB: phi tiêu shuriken 4 frame xoay, nảy tường tối đa 2 lần, sát thương mỗi lần nảy
  boba, // Trà sữa: đạn trân châu nảy nhẹ, trúng quái hồi máu nhỏ + bong bóng nổ
  textbook, // Giáo trình (cận chiến): vung cung tròn 4 frame + vệt quét, đẩy lùi quái
}

/// Kiểu hiển thị hoạt ảnh của đạn trong BulletComponent
enum BulletVisualStyle { standard, penInk, usbShuriken, bobaPearl }

/// Cấu hình dữ liệu (Data-Driven) kết hợp Strategy cho từng loại vũ khí.
/// Kế thừa [WeaponInfo] để giữ tương thích hoàn toàn với toàn bộ HUD/loadout hiện có.
class WeaponConfig extends WeaponInfo {
  final WeaponKind kind;
  final double fireRate; // Số lần bắn/vung mỗi giây
  final double speed;
  final int pierce; // Số mục tiêu xuyên qua (999 = xuyên toàn bộ)
  final int bounce; // Số lần nảy tường tối đa
  final double knockback; // Lực đẩy lùi quái (px)
  final double brainpowerCost; // Mức tiêu hao Chất Xám mỗi lần bắn
  final double
  chargeDuration; // Thời gian giữ nút nạp trước khi bắn (Laptop = 0.4s)
  final double healOnHit; // Máu hồi cho người chơi mỗi lần trúng (Trà sữa)
  final double meleeRadius; // Bán kính quét cận chiến (Giáo trình)
  final double meleeArcRadians; // Góc quét cung tròn cận chiến
  final BulletVisualStyle bulletVisualStyle;
  final Color secondaryColor;
  final int hitParticleCount;
  final bool hitBubbleEffect;
  final String
  sfxHook; // Tên file âm thanh riêng (để trống '' nếu chưa có file)
  final WeaponStrategy strategy;

  const WeaponConfig({
    required this.kind,
    required super.name,
    required super.assetPath,
    required super.flamePath,
    required this.fireRate,
    required super.damage,
    required this.speed,
    required this.pierce,
    required this.bounce,
    required this.knockback,
    required super.bulletColor,
    required this.secondaryColor,
    required this.strategy,
    this.brainpowerCost = 1.0,
    this.chargeDuration = 0.0,
    this.healOnHit = 0.0,
    this.meleeRadius = 0.0,
    this.meleeArcRadians = 0.0,
    this.bulletVisualStyle = BulletVisualStyle.standard,
    this.hitParticleCount = 4,
    this.hitBubbleEffect = false,
    this.sfxHook = '',
    super.bulletCount = 1,
    super.spreadAngleRadians = 0.0,
  }) : super(fireCooldown: 1.0 / fireRate, bulletSpeed: speed);

  // ===========================================================================
  // KHAI BÁO 5 VŨ KHÍ CHUẨN CỦA SINH VIÊN HUIT
  // ===========================================================================

  /// 1. Bút bi: bắn liên thanh siêu nhanh, đạn mực điện tự xuyên 1 quái
  static const WeaponConfig pen = WeaponConfig(
    kind: WeaponKind.pen,
    name: 'Bút Bi Thần Tốc',
    assetPath: 'assets/images/${GameConstants.weaponPenPath}',
    flamePath: GameConstants.weaponPenPath,
    fireRate: 5.5, // cooldown ~0.18s
    damage: 24.0,
    speed: 660.0,
    pierce: 1,
    bounce: 0,
    knockback: 6.0,
    brainpowerCost: 1.0,
    bulletColor: GameConstants.pixelCyan,
    secondaryColor: GameConstants.pixelHuitBlue,
    bulletVisualStyle: BulletVisualStyle.penInk,
    hitParticleCount: 4,
    sfxHook: GameConstants.sfxShootAudio,
    strategy: PenWeaponStrategy(),
  );

  /// 2. Laptop: giữ nạp 0.4s bắn laser xuyên mọi quái trên đường thẳng + glow + giật nhẹ camera
  static const WeaponConfig laptop = WeaponConfig(
    kind: WeaponKind.laptop,
    name: 'Laptop Laser Code',
    assetPath: 'assets/images/${GameConstants.weaponLaptopPath}',
    flamePath: GameConstants.weaponLaptopPath,
    fireRate: 2.0,
    damage: 64.0,
    speed: 1400.0,
    pierce: 999,
    bounce: 0,
    knockback: 16.0,
    brainpowerCost: 3.0,
    chargeDuration: 0.40,
    bulletColor: GameConstants.pixelCyan,
    secondaryColor: GameConstants.pixelWhite,
    hitParticleCount: 6,
    sfxHook: GameConstants.sfxLaserAudio,
    strategy: LaptopLaserWeaponStrategy(),
  );

  /// 3. USB: phi tiêu xoay cỡ lớn, tự động nảy truy đuổi giữa các quái tối đa 2 lần (+ nảy tường)
  static const WeaponConfig usb = WeaponConfig(
    kind: WeaponKind.usb,
    name: 'USB Phi Tiêu',
    assetPath: 'assets/images/${GameConstants.weaponUsbPath}',
    flamePath: GameConstants.weaponUsbPath,
    fireRate: 3.0,
    damage: 32.0,
    speed: 540.0,
    pierce: 0,
    bounce: 2,
    knockback: 10.0,
    brainpowerCost: 2.0,
    bulletColor: GameConstants.pixelGold,
    secondaryColor: GameConstants.pixelCyan,
    bulletVisualStyle: BulletVisualStyle.usbShuriken,
    hitParticleCount: 6,
    sfxHook: GameConstants.sfxUsbAudio,
    strategy: UsbShurikenWeaponStrategy(),
  );

  /// 4. Trà sữa: shotgun bắn chùm 3 viên trân châu hình quạt, nổ bong bóng làm chậm & hồi máu
  static const WeaponConfig boba = WeaponConfig(
    kind: WeaponKind.boba,
    name: 'Trà Sữa Trân Châu',
    assetPath: 'assets/images/${GameConstants.weaponBobaPath}',
    flamePath: GameConstants.weaponBobaPath,
    fireRate: 2.6,
    damage: 18.0,
    speed: 440.0,
    pierce: 0,
    bounce: 0,
    knockback: 10.0,
    brainpowerCost: 1.5,
    healOnHit: GameConstants.maxLifestealPerHit,
    bulletColor: GameConstants.pixelTan,
    secondaryColor: GameConstants.pixelEmerald,
    bulletVisualStyle: BulletVisualStyle.bobaPearl,
    hitParticleCount: 7,
    hitBubbleEffect: true,
    sfxHook: GameConstants.sfxBobaAudio,
    bulletCount: 3,
    spreadAngleRadians: 0.34,
    strategy: BobaWeaponStrategy(),
  );

  /// 5. Giáo trình (cận chiến): vung theo cung tròn 4 frame + vệt quét, đẩy lùi quái mạnh
  static const WeaponConfig textbook = WeaponConfig(
    kind: WeaponKind.textbook,
    name: 'Giáo Trình Đại Cương',
    assetPath: 'assets/images/${GameConstants.weaponTextbookPath}',
    flamePath: GameConstants.weaponTextbookPath,
    fireRate: 2.5,
    damage: 46.0,
    speed: 0.0,
    pierce: 999,
    bounce: 0,
    knockback: 36.0,
    meleeRadius: 96.0,
    meleeArcRadians: 2.25, // ~129 độ
    bulletColor: GameConstants.pixelGold,
    secondaryColor: GameConstants.pixelWhite,
    hitParticleCount: 5,
    sfxHook: GameConstants.sfxMeleeAudio,
    strategy: TextbookMeleeWeaponStrategy(),
  );

  static const List<WeaponConfig> allWeapons = [
    pen,
    laptop,
    usb,
    boba,
    textbook,
  ];
}

// =============================================================================
// STRATEGY PATTERN CHO 5 LOẠI VŨ KHÍ (TUÂN THỦ POOL & 0 ALLOCATION Ở NHIỆM VỤ 2)
// =============================================================================

abstract class WeaponStrategy {
  const WeaponStrategy();

  /// Xử lý khi người chơi đang giữ hoặc nhả nút bắn trong mỗi frame.
  /// Trả về true nếu vũ khí vừa khai hỏa (để đặt lại cooldown).
  bool updateAndTryFire({
    required PlayerComponent player,
    required HuitDeadlineGame game,
    required WeaponConfig config,
    required Vector2 aimDir,
    required bool isShooting,
    required bool canFireNow,
    required double dt,
  }) {
    if (!isShooting || !canFireNow) {
      return false;
    }
    executeFire(player: player, game: game, config: config, aimDir: aimDir);
    return true;
  }

  void executeFire({
    required PlayerComponent player,
    required HuitDeadlineGame game,
    required WeaponConfig config,
    required Vector2 aimDir,
  });

  /// Cùng một đường phát đạn cho ba vũ khí; hỗ trợ chùm shotgun (Trà sữa), xuyên (Bút bi) và nảy truy đuổi (USB).
  static void fireProjectiles({
    required PlayerComponent player,
    required HuitDeadlineGame game,
    required WeaponConfig config,
    required Vector2 aimDir,
    required double bulletRadius,
    double rangeScale = 1,
  }) {
    final muzzle = player.weaponMuzzlePosition;
    final x = muzzle.x, y = muzzle.y;
    final split = player.hasUpgrade(RunUpgrade.splitShot);
    final evolved = player.evolved(config.kind);
    final evolution = WeaponEvolution.forWeapon(config.kind);
    final bounce =
        config.bounce + (player.hasUpgrade(RunUpgrade.ricochet) ? 1 : 0);
    final baseCount = config.bulletCount.clamp(1, 5);
    final totalCount = baseCount + (split ? 2 : 0);
    final baseAngle = math.atan2(aimDir.y, aimDir.x);
    final stepAngle = baseCount > 1
        ? config.spreadAngleRadians / (baseCount - 1)
        : 0.18;
    final centerIdx = (totalCount - 1) * 0.5;
    final basePierce = config.pierce + (evolved && config.kind == WeaponKind.pen ? 1 : 0);
    final isBoba = config.kind == WeaponKind.boba;
    final isUsb = config.kind == WeaponKind.usb;

    for (var i = 0; i < totalCount; i++) {
      final offset = i - centerIdx;
      final isExtraSplit = split && (i == 0 || i == totalCount - 1);
      final angle = baseAngle + offset * stepAngle;
      final dx = math.cos(angle);
      final dy = math.sin(angle);
      final multiplier = isExtraSplit ? 0.5 : 1.0;
      final evoDamageBonus = (evolved && isBoba) ? 1.25 : 1.0;
      game.spawnBullet(
        x: x,
        y: y,
        dirX: dx,
        dirY: dy,
        collisionStartX: player.position.x,
        collisionStartY: player.position.y,
        damage:
            config.damage *
            player.damageMultiplier *
            multiplier *
            evoDamageBonus,
        speed: config.speed,
        color: evolved ? evolution.color : config.bulletColor,
        secondaryColor: config.secondaryColor,
        maxDistance: GameConstants.bulletMaxDistance * rangeScale,
        isEnemyBullet: false,
        bulletRadius: bulletRadius + (evolved && isBoba ? 2.0 : 0.0),
        visualStyle: config.bulletVisualStyle,
        remainingBounces:
            bounce + (evolved && isUsb && !isExtraSplit ? 1 : 0),
        remainingPierces: !isExtraSplit ? basePierce : 0,
        slowOnHit: isBoba,
        seekOnBounce: isUsb,
        healOnHit: !isExtraSplit ? config.healOnHit : 0,
        bubbleOnHit: config.hitBubbleEffect,
        knockback: config.knockback * (isExtraSplit ? 0.65 : 1.0),
      );
    }
  }

  static void playWeaponSfx(WeaponConfig config) =>
      AudioSettingsService.instance.playWeaponSfx(config.sfxHook);
}

/// 1. Strategy Bút Bi: Bắn nhanh đạn mực 3 frame + vệt xanh ngắn + muzzle flash nhỏ từ pool
class PenWeaponStrategy extends WeaponStrategy {
  const PenWeaponStrategy();

  @override
  void executeFire({
    required PlayerComponent player,
    required HuitDeadlineGame game,
    required WeaponConfig config,
    required Vector2 aimDir,
  }) {
    WeaponStrategy.playWeaponSfx(config);
    final muzzle = player.weaponMuzzlePosition;
    final tipX = muzzle.x;
    final tipY = muzzle.y;

    // Muzzle flash sáng ở đầu ngòi bút (lấy từ pool trong CombatVfxLayerComponent)
    game.spawnMuzzleFlash(
      x: tipX,
      y: tipY,
      color: config.bulletColor,
      radius: 9.0,
    );

    WeaponStrategy.fireProjectiles(
      player: player,
      game: game,
      config: config,
      aimDir: aimDir,
      bulletRadius: 8.0,
      rangeScale: 1.15,
    );
  }
}

/// 2. Strategy Laptop: Giữ nút nạp 0.4s rồi bắn tia laser xuyên toàn bộ quái trên đường thẳng
class LaptopLaserWeaponStrategy extends WeaponStrategy {
  const LaptopLaserWeaponStrategy();

  @override
  bool updateAndTryFire({
    required PlayerComponent player,
    required HuitDeadlineGame game,
    required WeaponConfig config,
    required Vector2 aimDir,
    required bool isShooting,
    required bool canFireNow,
    required double dt,
  }) {
    if (!isShooting) {
      player.weaponChargeTimer = 0.0;
      return false;
    }
    if (!canFireNow) {
      return false;
    }

    player.weaponChargeTimer += dt;
    final muzzle = player.weaponMuzzlePosition;
    final tipX = muzzle.x;
    final tipY = muzzle.y;

    final chargeDuration =
        config.chargeDuration * (player.evolved(WeaponKind.laptop) ? .7 : 1);
    // Tụ năng lượng dùng VFX đã có
    if (player.weaponChargeTimer < chargeDuration) {
      final progress = (player.weaponChargeTimer / chargeDuration).clamp(
        0.0,
        1.0,
      );
      game.updateChargingOrb(
        x: tipX,
        y: tipY,
        progress: progress,
        color: config.bulletColor,
      );
      return false;
    }

    player.weaponChargeTimer = 0.0;
    executeFire(player: player, game: game, config: config, aimDir: aimDir);
    return true;
  }

  @override
  void executeFire({
    required PlayerComponent player,
    required HuitDeadlineGame game,
    required WeaponConfig config,
    required Vector2 aimDir,
  }) {
    WeaponStrategy.playWeaponSfx(config);
    final laserLength = game.arena.clipRay(
      player.position.x,
      player.position.y,
      aimDir.x,
      aimDir.y,
      640,
    );
    const beamHalfWidth = 14.0;
    final muzzle = player.weaponMuzzlePosition;
    // Laser kiểm tra sát thương từ thân để không bỏ lọt quái đang áp sát.
    final startX = player.position.x;
    final startY = player.position.y;
    final endX = startX + aimDir.x * laserLength;
    final endY = startY + aimDir.y * laserLength;
    final finalDamage = config.damage * player.damageMultiplier;

    // Hiệu ứng tia laser kéo dài + glow từ pool & giật nhẹ camera
    game.spawnLaserBeam(
      startX: muzzle.x,
      startY: muzzle.y,
      endX: endX,
      endY: endY,
      coreColor: config.secondaryColor,
      glowColor: config.bulletColor,
    );
    game.triggerScreenShake(intensity: 2.0, duration: 0.12);

    final abx = endX - startX;
    final aby = endY - startY;
    final abLenSq = abx * abx + aby * aby;

    // Xuyên MỌI quái trên đường thẳng (dùng snapshot tránh RangeError khi nổ dây chuyền)
    final enemies = List.of(game.enemies);
    for (int i = enemies.length - 1; i >= 0; i--) {
      final enemy = enemies[i];
      if (!enemy.isMounted || enemy.isDead || enemy.isVanishing) {
        continue;
      }
      final hitR = enemy.size.x * 0.45 + beamHalfWidth;
      if (_segmentHitsCircle(
        startX,
        startY,
        abx,
        aby,
        abLenSq,
        enemy.position.x,
        enemy.position.y,
        hitR,
      )) {
        enemy.takeDamage(
          finalDamage,
          aimDir,
          knockbackDistance: config.knockback,
        );
      }
    }

    final boss = game.boss;
    if (boss != null && boss.isMounted && !boss.isDead) {
      boss.hitConduitsAlongSegment(
        startX,
        startY,
        endX,
        endY,
        finalDamage,
        beamHalfWidth,
      );
      final bossR =
          (boss.size.x * GameConstants.bossHitboxRatio) * 0.5 + beamHalfWidth;
      if (_segmentHitsCircle(
        startX,
        startY,
        abx,
        aby,
        abLenSq,
        boss.position.x,
        boss.position.y,
        bossR,
      )) {
        boss.takeDamage(finalDamage);
      }
    }
  }

  static bool _segmentHitsCircle(
    double ax,
    double ay,
    double abx,
    double aby,
    double abLenSq,
    double cx,
    double cy,
    double radius,
  ) {
    double closestX = ax;
    double closestY = ay;
    if (abLenSq > 0.000001) {
      double t = ((cx - ax) * abx + (cy - ay) * aby) / abLenSq;
      if (t < 0.0) {
        t = 0.0;
      } else if (t > 1.0) {
        t = 1.0;
      }
      closestX = ax + abx * t;
      closestY = ay + aby * t;
    }
    final dx = cx - closestX;
    final dy = cy - closestY;
    return (dx * dx + dy * dy) <= radius * radius;
  }
}

/// 3. Strategy USB: Ném xoay 4 frame như shuriken, nảy tường tối đa 2 lần, sát thương mỗi lần nảy
class UsbShurikenWeaponStrategy extends WeaponStrategy {
  const UsbShurikenWeaponStrategy();

  @override
  void executeFire({
    required PlayerComponent player,
    required HuitDeadlineGame game,
    required WeaponConfig config,
    required Vector2 aimDir,
  }) {
    WeaponStrategy.playWeaponSfx(config);

    final muzzle = player.weaponMuzzlePosition;
    final tipX = muzzle.x;
    final tipY = muzzle.y;
    game.spawnMuzzleFlash(
      x: tipX,
      y: tipY,
      color: config.bulletColor,
      radius: 8.5,
    );

    WeaponStrategy.fireProjectiles(
      player: player,
      game: game,
      config: config,
      aimDir: aimDir,
      bulletRadius: 11.5,
      rangeScale: 1.55,
    );
  }
}

/// 4. Strategy Trà Sữa: Đạn trân châu nảy nhẹ, trúng quái hồi máu nhỏ cho người chơi + nổ bong bóng
class BobaWeaponStrategy extends WeaponStrategy {
  const BobaWeaponStrategy();

  @override
  void executeFire({
    required PlayerComponent player,
    required HuitDeadlineGame game,
    required WeaponConfig config,
    required Vector2 aimDir,
  }) {
    WeaponStrategy.playWeaponSfx(config);

    final muzzle = player.weaponMuzzlePosition;
    final tipX = muzzle.x;
    final tipY = muzzle.y;
    game.spawnMuzzleFlash(
      x: tipX,
      y: tipY,
      color: config.secondaryColor,
      radius: 9.5,
    );

    WeaponStrategy.fireProjectiles(
      player: player,
      game: game,
      config: config,
      aimDir: aimDir,
      bulletRadius: 9.5,
      rangeScale: 0.78,
    );
  }
}

/// 5. Strategy Giáo Trình (Cận chiến): Vung theo cung tròn 4 frame + vệt quét, đẩy lùi quái
class TextbookMeleeWeaponStrategy extends WeaponStrategy {
  const TextbookMeleeWeaponStrategy();

  @override
  void executeFire({
    required PlayerComponent player,
    required HuitDeadlineGame game,
    required WeaponConfig config,
    required Vector2 aimDir,
  }) {
    WeaponStrategy.playWeaponSfx(config);
    final px = player.position.x;
    final py = player.position.y;
    final centerAngle = math.atan2(aimDir.y, aimDir.x);
    final finalDamage =
        config.damage *
        player.damageMultiplier *
        (player.evolved(WeaponKind.textbook) ? .9 : 1);
    final evolved = player.evolved(WeaponKind.textbook);
    final radius = config.meleeRadius * (evolved ? 1.15 : 1);
    final arc = config.meleeArcRadians * (evolved ? 1.4 : 1);
    final minCos = math.cos(arc * 0.5);

    // Kích hoạt hoạt ảnh vung 4 frame + vệt quét cung tròn từ pool trong CombatVfxLayerComponent
    game.spawnMeleeSlashArc(
      x: px,
      y: py,
      centerAngle: centerAngle,
      sweepRadians: arc,
      radius: radius,
      primaryColor: config.bulletColor,
      secondaryColor: config.secondaryColor,
    );

    // Kiểm tra quái nằm trong hình quạt cận chiến (dùng snapshot tránh RangeError khi nổ dây chuyền)
    final enemies = List.of(game.enemies);
    for (int i = enemies.length - 1; i >= 0; i--) {
      final enemy = enemies[i];
      if (!enemy.isMounted || enemy.isDead || enemy.isVanishing) {
        continue;
      }
      final dx = enemy.position.x - px;
      final dy = enemy.position.y - py;
      final distSq = dx * dx + dy * dy;
      final maxR = radius + enemy.size.x * 0.45;
      if (distSq > maxR * maxR) {
        continue;
      }
      // Quái áp sát (< 26px) luôn trúng; ở xa hơn kiểm tra góc hình quạt
      bool inCone = distSq <= 26.0 * 26.0;
      if (!inCone && distSq > 0.0001) {
        final invDist = 1.0 / math.sqrt(distSq);
        final dot = (dx * invDist) * aimDir.x + (dy * invDist) * aimDir.y;
        inCone = dot >= minCos;
      }
      if (inCone &&
          !game.arena.blocksShot(px, py, enemy.position.x, enemy.position.y)) {
        enemy.takeDamage(
          finalDamage,
          aimDir,
          knockbackDistance: config.knockback,
        );
      }
    }

    final boss = game.boss;
    if (boss != null && boss.isMounted && !boss.isDead) {
      boss.hitConduitsInArc(
        px,
        py,
        aimDir.x,
        aimDir.y,
        radius,
        minCos,
        finalDamage,
      );
      final dx = boss.position.x - px;
      final dy = boss.position.y - py;
      final distSq = dx * dx + dy * dy;
      final maxR = radius + (boss.size.x * GameConstants.bossHitboxRatio) * 0.5;
      if (distSq <= maxR * maxR) {
        boss.takeDamage(finalDamage);
      }
    }
  }
}
