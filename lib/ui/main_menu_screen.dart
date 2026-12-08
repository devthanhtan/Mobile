import 'package:flame/game.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../constants.dart';
import '../game/lobby_game.dart';
import '../models/player_class.dart';
import '../models/progression.dart';
import '../models/stage_info.dart';
import '../services/audio_settings_service.dart';
import '../services/stage_progress_service.dart';
import '../services/progression_service.dart';
import 'game_screen.dart';
import 'widgets/audio_settings_dialog.dart';
import 'widgets/game_controls.dart';
import 'widgets/game_help_dialog.dart';
import 'widgets/stage_map_dialog.dart';
import 'widgets/workshop_dialog.dart';

/// Màn hình Sảnh chờ tương tác kiểu Soul Knight:
/// đi tới chỗ đồng đội để đổi nhân vật & đi vào cổng mở bản đồ chọn màn
class MainMenuScreen extends StatefulWidget {
  final LobbyGame? lobbyGameOverride;

  const MainMenuScreen({super.key, this.lobbyGameOverride});

  @override
  State<MainMenuScreen> createState() => _MainMenuScreenState();
}

class _MainMenuScreenState extends State<MainMenuScreen> {
  late final LobbyGame _lobbyGame;
  StageInfo _lastSelectedStage = StageInfo.defaultStage;
  int _highScore = 0;
  bool _isMapOpen = false;

  @override
  void initState() {
    super.initState();
    _lobbyGame =
        widget.lobbyGameOverride ??
        LobbyGame(
          onPortalEntered: _openStageMapSelector,
          onShopNpcEntered: _openWorkshop,
          // [TẠM THỜI] Khu vực test Boss nhanh ngay trong Sảnh chờ
          onBossTestEntered: _openQuickBossTestPicker,
        );
    _loadHighScore();
    AudioSettingsService.instance.ensureBgmPlaying();
    StageProgressService.instance.init();
    ProgressionService.instance.init();
  }

  Future<void> _loadHighScore() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!mounted) {
        return;
      }
      setState(() {
        _highScore = prefs.getInt(GameConstants.highScoreKey) ?? 0;
      });
    } catch (_) {}
  }

  Future<void> _openStageMapSelector() =>
      _openStagePicker(quickBossTest: false);

  Future<void> _openQuickBossTestPicker() =>
      _openStagePicker(quickBossTest: true);

  Future<void> _openStagePicker({required bool quickBossTest}) async {
    if (_isMapOpen || !mounted) {
      return;
    }
    _isMapOpen = true;
    final wasPaused = _lobbyGame.paused;
    _lobbyGame.setMoveDirection(Vector2.zero());
    _lobbyGame.pauseEngine();
    try {
      AudioSettingsService.instance.playUiClick();
      final chosenStage = quickBossTest
          ? await _QuickBossTestDialog.show(context)
          : await StageMapDialog.show(
              context,
              selectedClass: _lobbyGame.selectedClass,
              initialStage: _lastSelectedStage,
            );
      if (chosenStage != null && mounted) {
        _lastSelectedStage = chosenStage;
        await Navigator.of(context).push(
          MaterialPageRoute(
            builder: (context) => GameScreen(
              selectedClass: _lobbyGame.selectedClass,
              selectedStage: chosenStage,
              quickBossTest: quickBossTest,
            ),
          ),
        );
        if (mounted) _loadHighScore();
      }
    } finally {
      if (mounted) {
        _isMapOpen = false;
        _lobbyGame.clearPortalTriggerCooldown();
        _lobbyGame.clearBossTestTriggerCooldown();
        _lobbyGame.setMoveDirection(Vector2.zero());
        if (!wasPaused && ModalRoute.of(context)?.isCurrent == true) {
          _lobbyGame.resumeEngine();
        }
      }
    }
  }

  Future<void> _openAudioSettings() =>
      _withLobbyPaused(() => AudioSettingsDialog.show(context));

  Future<void> _openHelp() => _withLobbyPaused(() async {
    await GameHelpDialog.show(context);
    return null;
  });

  Future<void> _openWorkshop() => _withLobbyPaused(() async {
    await WorkshopDialog.show(context, _lobbyGame.selectedClass);
    return null;
  });

  Future<void> _withLobbyPaused(Future<SettingsAction?> Function() open) async {
    if (_isMapOpen || !mounted) return;
    _isMapOpen = true;
    final wasPaused = _lobbyGame.paused;
    _lobbyGame.setMoveDirection(Vector2.zero());
    _lobbyGame.pauseEngine();
    AudioSettingsService.instance.playUiClick();
    SettingsAction? action;
    try {
      action = await open();
    } finally {
      _isMapOpen = false;
      if (mounted && action == null && !wasPaused) {
        _lobbyGame.setMoveDirection(Vector2.zero());
        _lobbyGame.resumeEngine();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    // Phát hiện màn hình nhỏ (như 640x360) để co gọn padding & chữ, tránh overflow
    final screenSize = MediaQuery.sizeOf(context);
    final isCompact = screenSize.width < 720 || screenSize.height < 380;

    return Scaffold(
      backgroundColor: GameConstants.backgroundColor,
      body: Stack(
        fit: StackFit.expand,
        children: [
          // 1. Phòng chờ Safe Room có thể điều khiển nhân vật đi lại
          RepaintBoundary(child: GameWidget(game: _lobbyGame)),

          // 2. Thanh HUD phía trên (Hồ sơ SV góc trái + Chỉ dẫn giữa + Nút tiện ích phải)
          SafeArea(
            child: Align(
              alignment: Alignment.topCenter,
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: isCompact ? 8.0 : GameConstants.hudTopPaddingH,
                  vertical: isCompact ? 6.0 : GameConstants.hudTopPaddingV,
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Góc trên trái: Thẻ hồ sơ sinh viên HUIT
                    RepaintBoundary(
                      child: ValueListenableBuilder<PlayerClassInfo>(
                        valueListenable: _lobbyGame.selectedClassNotifier,
                        builder: (context, hero, _) {
                          return ListenableBuilder(
                            listenable: ProgressionService.instance,
                            builder: (context, _) => _HeroProfileCard(
                              hero: hero,
                              stats: ProgressionService.instance.loadout
                                  .statsFor(hero),
                              highScore: _highScore,
                              isCompact: isCompact,
                            ),
                          );
                        },
                      ),
                    ),
                    SizedBox(width: isCompact ? 6.0 : 10.0),

                    // Góc trên giữa: Thanh chỉ dẫn ngữ cảnh gọn gàng (không chặn cảm ứng)
                    Expanded(
                      child: RepaintBoundary(
                        child: ValueListenableBuilder<LobbyInteractionTarget>(
                          valueListenable: _lobbyGame.nearbyInteractionNotifier,
                          builder: (context, target, _) {
                            return _LobbyContextBanner(
                              target: target,
                              isCompact: isCompact,
                            );
                          },
                        ),
                      ),
                    ),
                    SizedBox(width: isCompact ? 6.0 : 10.0),

                    // Góc trên phải: Nút tạm Test Boss + Bản đồ Màn chơi + Cài đặt âm thanh
                    RepaintBoundary(
                      child: _LobbyTopActions(
                        isCompact: isCompact,
                        onOpenBossTest: _openQuickBossTestPicker,
                        onOpenStageMap: _openStageMapSelector,
                        onOpenAudioSettings: _openAudioSettings,
                        onOpenHelp: _openHelp,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),

          SafeArea(
            child: Align(
              alignment: Alignment.topRight,
              child: Padding(
                padding: EdgeInsets.only(
                  right: isCompact ? 12 : 24,
                  top: isCompact ? 124 : 86,
                ),
                child: ListenableBuilder(
                  listenable: ProgressionService.instance,
                  builder: (context, _) => OutlinedButton.icon(
                    key: const Key('lobby_workshop_button'),
                    onPressed: _openWorkshop,
                    style: OutlinedButton.styleFrom(
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(
                          GameConstants.hudCornerRadius,
                        ),
                      ),
                      backgroundColor: GameConstants.hudSurfaceColor,
                      foregroundColor: GameConstants.pixelGold,
                      side: const BorderSide(
                        color: GameConstants.pixelGold,
                        width: 2,
                      ),
                      padding: EdgeInsets.symmetric(
                        horizontal: isCompact ? 10 : 12,
                        vertical: isCompact ? 8 : 10,
                      ),
                    ),
                    icon: Image.asset(
                      'assets/images/${GameConstants.npcAdvisorPath}',
                      width: 24,
                      height: 24,
                      filterQuality: FilterQuality.none,
                    ),
                    label: Text(
                      'HỖ TRỢ SV\n${ProgressionService.instance.coins} ĐC • ${ProgressionService.instance.trainingPoints} ĐRL',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),

          // 3. Joystick di chuyển góc dưới trái
          SafeArea(
            child: Align(
              alignment: Alignment.bottomLeft,
              child: Padding(
                padding: EdgeInsets.only(
                  left: isCompact ? 14.0 : GameConstants.hudBottomMarginH,
                  bottom: isCompact ? 12.0 : GameConstants.hudBottomMarginV,
                ),
                child: RepaintBoundary(
                  child: VirtualJoystick(
                    size: isCompact ? 108.0 : GameConstants.hudJoystickSize,
                    knobRadius: isCompact
                        ? 20.0
                        : GameConstants.hudJoystickKnobRadius,
                    onDirectionChanged: _lobbyGame.setMoveDirection,
                  ),
                ),
              ),
            ),
          ),

          // 4. Nút Tương tác ngữ cảnh khung pixel ở góc dưới phải
          SafeArea(
            child: Align(
              alignment: Alignment.bottomRight,
              child: Padding(
                padding: EdgeInsets.only(
                  right: isCompact ? 16.0 : GameConstants.hudBottomMarginH + 4,
                  bottom: isCompact ? 14.0 : GameConstants.hudBottomMarginV + 4,
                ),
                child: RepaintBoundary(
                  child: ValueListenableBuilder<LobbyInteractionTarget>(
                    valueListenable: _lobbyGame.nearbyInteractionNotifier,
                    builder: (context, target, _) {
                      return _LobbyInteractButton(
                        target: target,
                        isCompact: isCompact,
                        onPressed: _lobbyGame.interactOrStep,
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Thẻ hồ sơ sinh viên HUIT ở góc trên trái:
/// Avatar pixel, tên class, khoa, 3 chỉ số nhanh (HP / TĐ / ST), 2 vũ khí và Kỷ lục
class _HeroProfileCard extends StatelessWidget {
  final PlayerClassInfo hero;
  final HeroStats stats;
  final int highScore;
  final bool isCompact;

  const _HeroProfileCard({
    required this.hero,
    required this.stats,
    required this.highScore,
    required this.isCompact,
  });

  String _shortDepartment(PlayerClassType type) {
    switch (type) {
      case PlayerClassType.it:
        return 'Khoa CNTT • HUIT';
      case PlayerClassType.food:
        return 'Khoa Thực Phẩm';
      case PlayerClassType.eco:
        return 'Khoa Quản Trị KD';
    }
  }

  @override
  Widget build(BuildContext context) {
    final avatarSize = isCompact ? 26.0 : 34.0;
    final weaponSize = isCompact ? 18.0 : 22.0;

    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: isCompact ? 204.0 : 260.0),
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: isCompact ? 7.0 : 9.0,
          vertical: isCompact ? 5.0 : 6.0,
        ),
        decoration: GameConstants.hudPixelBoxDecoration(
          color: GameConstants.hudSurfaceColor,
          borderColor: hero.themeColor,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Hàng 1: Avatar pixel + Tên lớp/Khoa + Huy hiệu Kỷ lục
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(2),
                  decoration: BoxDecoration(
                    color: GameConstants.pixelPanelDark,
                    borderRadius: BorderRadius.circular(
                      GameConstants.hudBarCornerRadius,
                    ),
                    border: Border.all(
                      color: hero.themeColor.withValues(alpha: 0.8),
                      width: 1.5,
                    ),
                  ),
                  child: Image.asset(
                    hero.spriteAssetPath,
                    width: avatarSize,
                    height: avatarSize,
                    filterQuality: FilterQuality.none,
                  ),
                ),
                SizedBox(width: isCompact ? 6.0 : 8.0),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        hero.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GameConstants.hudTextStyle(
                          fontSize: isCompact ? 10.0 : 11.5,
                          color: hero.themeColor,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      Text(
                        _shortDepartment(hero.type),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GameConstants.hudTextStyle(
                          fontSize: isCompact ? 8.5 : 9.0,
                          color: GameConstants.hudTextSecondaryColor,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 4),
                // Huy hiệu Kỷ lục màu vàng pixel
                Container(
                  padding: EdgeInsets.symmetric(
                    horizontal: isCompact ? 4.0 : 6.0,
                    vertical: 2.5,
                  ),
                  decoration: BoxDecoration(
                    color: GameConstants.pixelPanelDark,
                    borderRadius: BorderRadius.circular(
                      GameConstants.hudBarCornerRadius,
                    ),
                    border: Border.all(
                      color: GameConstants.hudGoldColor.withValues(alpha: 0.85),
                      width: 1.2,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.emoji_events_rounded,
                        color: GameConstants.hudGoldColor,
                        size: isCompact ? 11.0 : 12.0,
                      ),
                      const SizedBox(width: 2),
                      Text(
                        isCompact ? 'KL:$highScore' : 'Kỷ lục $highScore',
                        style: GameConstants.hudTextStyle(
                          fontSize: isCompact ? 8.5 : 9.0,
                          color: GameConstants.hudGoldColor,
                          fontWeight: FontWeight.w900,
                          tabularNumbers: true,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),

            SizedBox(height: isCompact ? 4.0 : 5.0),
            Container(
              height: 1,
              color: GameConstants.cardBorderColor.withValues(alpha: 0.45),
            ),
            SizedBox(height: isCompact ? 4.0 : 5.0),

            // Hàng 2: 3 chỉ số nhanh (HP, Tốc độ, Sát thương) + 2 icon vũ khí đang mang
            Row(
              children: [
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _buildStatChip(
                          icon: Icons.favorite_rounded,
                          text: 'HP ${stats.maxHp.toInt()}',
                          color: GameConstants.pixelEmerald,
                        ),
                        const SizedBox(width: 4),
                        _buildStatChip(
                          icon: Icons.speed_rounded,
                          text: 'TĐ ${stats.moveSpeed.toInt()}',
                          color: GameConstants.pixelCyan,
                        ),
                        const SizedBox(width: 4),
                        _buildStatChip(
                          icon: Icons.local_fire_department_rounded,
                          text: 'ST ${(stats.damageMultiplier * 100).round()}%',
                          color: GameConstants.pixelOrange,
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                // 2 ô icon vũ khí đang trang bị
                _buildWeaponIconBox(
                  assetPath: hero.primaryWeapon.assetPath,
                  slotLabel: '1',
                  borderColor: hero.themeColor,
                  size: weaponSize,
                ),
                const SizedBox(width: 4),
                _buildWeaponIconBox(
                  assetPath: hero.secondaryWeapon.assetPath,
                  slotLabel: '2',
                  borderColor: GameConstants.cardBorderColor,
                  size: weaponSize,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatChip({
    required IconData icon,
    required String text,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      decoration: BoxDecoration(
        color: GameConstants.pixelPanelDark,
        borderRadius: BorderRadius.circular(GameConstants.hudBarCornerRadius),
        border: Border.all(color: color.withValues(alpha: 0.45), width: 1),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 10, color: color),
          const SizedBox(width: 2),
          Text(
            text,
            style: GameConstants.hudTextStyle(
              fontSize: 8.8,
              color: GameConstants.hudTextPrimaryColor,
              fontWeight: FontWeight.w800,
              tabularNumbers: true,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildWeaponIconBox({
    required String assetPath,
    required String slotLabel,
    required Color borderColor,
    required double size,
  }) {
    return Container(
      width: size + 4,
      height: size + 4,
      decoration: BoxDecoration(
        color: GameConstants.pixelPanelDark,
        borderRadius: BorderRadius.circular(GameConstants.hudBarCornerRadius),
        border: Border.all(color: borderColor, width: 1.4),
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Padding(
            padding: const EdgeInsets.all(2),
            child: Image.asset(
              assetPath,
              width: size - 2,
              height: size - 2,
              fit: BoxFit.contain,
              filterQuality: FilterQuality.none,
            ),
          ),
          Positioned(
            right: 1,
            bottom: 0,
            child: Text(
              slotLabel,
              style: GameConstants.hudTextStyle(
                fontSize: 7.0,
                color: GameConstants.hudGoldColor,
                fontWeight: FontWeight.w900,
                height: 1.0,
                tabularNumbers: true,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Thanh chỉ dẫn ngữ cảnh nhỏ gọn kiểu pixel ở góc trên giữa (không che nhân vật & không chặn chạm)
class _LobbyContextBanner extends StatelessWidget {
  final LobbyInteractionTarget target;
  final bool isCompact;

  const _LobbyContextBanner({required this.target, required this.isCompact});

  @override
  Widget build(BuildContext context) {
    final hero = target.hero;
    final Color borderColor;
    if (target.isPortal) {
      borderColor = GameConstants.pixelCyan;
    } else if (target.isShopNpc) {
      borderColor = GameConstants.pixelGold;
    } else if (target.isBossTest) {
      // [TẠM THỜI] Khu vực test Boss nhanh
      borderColor = GameConstants.pixelDangerRed;
    } else if (hero != null) {
      borderColor = hero.themeColor;
    } else {
      borderColor = GameConstants.cardBorderColor;
    }

    return IgnorePointer(
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: isCompact ? 236.0 : 330.0),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            padding: EdgeInsets.symmetric(
              horizontal: isCompact ? 8.0 : 10.0,
              vertical: isCompact ? 5.0 : 6.0,
            ),
            decoration: GameConstants.hudPixelBoxDecoration(
              color: GameConstants.hudSurfaceColor,
              borderColor: borderColor,
            ),
            child: _buildBannerContent(hero),
          ),
        ),
      ),
    );
  }

  Widget _buildBannerContent(PlayerClassInfo? hero) {
    // 1. Khi đứng gần cổng dịch chuyển
    if (target.isShopNpc) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.storefront_rounded,
            color: GameConstants.pixelGold,
            size: isCompact ? 16.0 : 18.0,
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'TRUNG TÂM HỖ TRỢ SV',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GameConstants.hudTextStyle(
                    fontSize: isCompact ? 10.5 : 11.5,
                    color: GameConstants.pixelGold,
                  ),
                ),
                Text(
                  'Bấm giao tiếp NPC để đổi Điểm Cộng & ĐRL',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GameConstants.hudTextStyle(
                    fontSize: isCompact ? 9.0 : 10.0,
                    color: GameConstants.pixelWhite,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ],
      );
    }

    if (target.isPortal) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.door_sliding_rounded,
            color: GameConstants.pixelCyan,
            size: isCompact ? 16.0 : 18.0,
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'CỔNG DỊCH CHUYỂN',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GameConstants.hudTextStyle(
                    fontSize: isCompact ? 9.5 : 10.5,
                    color: GameConstants.pixelCyan,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                Text(
                  'Nhấn VÀO CỔNG để chọn Màn 1-1 → 1-4',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: GameConstants.hudTextStyle(
                    fontSize: isCompact ? 8.5 : 9.5,
                    color: GameConstants.hudTextPrimaryColor,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ],
      );
    }

    // 1b. [TẠM THỜI] Khi đứng gần cổng Test Boss nhanh
    if (target.isBossTest) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.whatshot_rounded,
            color: GameConstants.pixelGold,
            size: isCompact ? 16.0 : 18.0,
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '[TẠM] CỔNG TEST BOSS',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GameConstants.hudTextStyle(
                    fontSize: isCompact ? 9.2 : 10.5,
                    color: GameConstants.pixelGold,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                Text(
                  'Nhấn TEST BOSS để đấu ngay 1 trong 4 Boss',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: GameConstants.hudTextStyle(
                    fontSize: isCompact ? 8.2 : 9.2,
                    color: GameConstants.hudTextPrimaryColor,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ],
      );
    }

    // 2. Khi đứng gần đồng đội trong sảnh
    if (hero != null) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(2),
            decoration: BoxDecoration(
              color: GameConstants.pixelPanelDark,
              borderRadius: BorderRadius.circular(
                GameConstants.hudBarCornerRadius,
              ),
              border: Border.all(color: hero.themeColor, width: 1.2),
            ),
            child: Image.asset(
              hero.spriteAssetPath,
              width: isCompact ? 20.0 : 24.0,
              height: isCompact ? 20.0 : 24.0,
              filterQuality: FilterQuality.none,
            ),
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${hero.name} • HP ${hero.maxHp.toInt()}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GameConstants.hudTextStyle(
                    fontSize: isCompact ? 9.5 : 10.5,
                    color: hero.themeColor,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                Text(
                  hero.description,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: GameConstants.hudTextStyle(
                    fontSize: isCompact ? 8.2 : 9.0,
                    color: GameConstants.hudTextPrimaryColor,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ],
      );
    }

    // 3. Bình thường: dòng hướng dẫn gọn, nằm sát mép trên không che nhân vật
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          Icons.explore_rounded,
          color: GameConstants.hudGoldColor,
          size: isCompact ? 14.0 : 16.0,
        ),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            isCompact
                ? 'Gặp đồng đội đổi NV • Vào cổng chọn màn'
                : 'Đi tới đồng đội để đổi NV • Vào cổng chọn Màn 1-1 → 1-4',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: GameConstants.hudTextStyle(
              fontSize: isCompact ? 8.8 : 9.5,
              color: GameConstants.hudTextPrimaryColor,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }
}

/// Cụm nút tiện ích góc trên phải: Nút tạm Test Boss + Bản đồ Chọn Màn + Cài đặt âm thanh (>=48dp)
class _LobbyTopActions extends StatelessWidget {
  final bool isCompact;
  final VoidCallback onOpenBossTest;
  final VoidCallback onOpenStageMap;
  final VoidCallback onOpenAudioSettings;
  final VoidCallback onOpenHelp;

  const _LobbyTopActions({
    required this.isCompact,
    required this.onOpenBossTest,
    required this.onOpenStageMap,
    required this.onOpenAudioSettings,
    required this.onOpenHelp,
  });

  @override
  Widget build(BuildContext context) {
    // Cộng thêm 2 lần độ dày viền để vùng bấm bên trong luôn đạt đủ >= 48x48dp
    const outerButtonSize =
        GameConstants.hudMinTouchTarget + GameConstants.hudBorderWidth * 2;
    final buttonGap = isCompact ? 5.0 : 8.0;

    Widget utility(
      Key key,
      IconData icon,
      String tooltip,
      VoidCallback onTap,
    ) => Container(
      width: outerButtonSize,
      height: outerButtonSize,
      decoration: GameConstants.hudPixelBoxDecoration(
        color: GameConstants.hudSurfaceColor,
        borderColor: GameConstants.cardBorderColor,
      ),
      child: Material(
        color: Colors.transparent,
        child: IconButton(
          key: key,
          tooltip: tooltip,
          onPressed: onTap,
          icon: Icon(icon, color: GameConstants.hudTextPrimaryColor, size: 22),
        ),
      ),
    );
    final settings = utility(
      const Key('lobby_audio_settings_button'),
      Icons.settings_rounded,
      'Cài đặt',
      onOpenAudioSettings,
    );
    final help = utility(
      const Key('lobby_help_button'),
      Icons.help_outline_rounded,
      'Hướng dẫn chơi',
      onOpenHelp,
    );

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        // [TẠM THỜI] Khu vực test Boss nhanh: nút chọn thẳng 4 Boss (>= 48dp)
        Container(
          constraints: const BoxConstraints(
            minWidth: outerButtonSize,
            minHeight: outerButtonSize,
          ),
          height: outerButtonSize,
          decoration: GameConstants.hudPixelBoxDecoration(
            color: GameConstants.hudBossPanelBgColor,
            borderColor: GameConstants.pixelDangerRed,
          ),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              key: const Key('lobby_boss_test_button'),
              borderRadius: BorderRadius.circular(
                GameConstants.hudCornerRadius,
              ),
              onTap: onOpenBossTest,
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: isCompact ? 6.0 : 8.0,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.whatshot_rounded,
                      color: GameConstants.hudGoldColor,
                      size: isCompact ? 15.0 : 17.0,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      isCompact ? 'BOSS' : '[TẠM] BOSS',
                      style: GameConstants.hudTextStyle(
                        fontSize: isCompact ? 9.5 : 10.5,
                        color: GameConstants.hudGoldColor,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        SizedBox(width: buttonGap),

        // Nút mở nhanh Bản đồ Chọn Màn (vùng chạm >= 48dp)
        Container(
          constraints: const BoxConstraints(
            minWidth: outerButtonSize,
            minHeight: outerButtonSize,
          ),
          height: outerButtonSize,
          decoration: GameConstants.hudPixelBoxDecoration(
            color: GameConstants.pixelPanelDark,
            borderColor: GameConstants.accentColor,
          ),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              key: const Key('lobby_stage_map_button'),
              borderRadius: BorderRadius.circular(
                GameConstants.hudCornerRadius,
              ),
              onTap: onOpenStageMap,
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: isCompact ? 6.0 : 9.0,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.map_rounded,
                      color: GameConstants.hudGoldColor,
                      size: isCompact ? 15.0 : 18.0,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      'Màn chơi',
                      style: GameConstants.hudTextStyle(
                        fontSize: isCompact ? 9.5 : 10.5,
                        color: GameConstants.hudTextPrimaryColor,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        SizedBox(width: buttonGap),

        if (isCompact)
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              settings,
              SizedBox(height: buttonGap),
              help,
            ],
          )
        else
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              help,
              SizedBox(width: buttonGap),
              settings,
            ],
          ),
      ],
    );
  }
}

/// Nút tương tác khung pixel nổi bật theo ngữ cảnh ở góc dưới phải (VÀO CỔNG / ĐỔI NV / LƯỚT)
class _LobbyInteractButton extends StatefulWidget {
  final LobbyInteractionTarget target;
  final bool isCompact;
  final VoidCallback onPressed;

  const _LobbyInteractButton({
    required this.target,
    required this.isCompact,
    required this.onPressed,
  });

  @override
  State<_LobbyInteractButton> createState() => _LobbyInteractButtonState();
}

class _LobbyInteractButtonState extends State<_LobbyInteractButton> {
  bool _isPressed = false;

  String _shortClassTag(PlayerClassType type) {
    switch (type) {
      case PlayerClassType.it:
        return 'SV IT';
      case PlayerClassType.food:
        return 'SV TP';
      case PlayerClassType.eco:
        return 'SV KT';
    }
  }

  @override
  Widget build(BuildContext context) {
    final target = widget.target;
    final buttonSize = widget.isCompact
        ? 84.0
        : GameConstants.hudLobbyInteractButtonSize;

    final IconData icon;
    final String label;
    final String subBadge;
    final Color accent;
    final Color borderColor;
    final Color bgColor;

    if (target.isPortal) {
      icon = Icons.door_sliding_rounded;
      label = 'VÀO CỔNG';
      subBadge = '1-1..1-4';
      accent = GameConstants.pixelCyan;
      borderColor = GameConstants.pixelCyan;
      bgColor = const Color(0xE6102B3D);
    } else if (target.isShopNpc) {
      icon = Icons.storefront_rounded;
      label = 'HỖ TRỢ SV';
      subBadge = 'NPC SHOP';
      accent = GameConstants.pixelGold;
      borderColor = GameConstants.pixelGold;
      bgColor = const Color(0xE62E2208);
    } else if (target.isBossTest) {
      // [TẠM THỜI] Khu vực test Boss nhanh
      icon = Icons.whatshot_rounded;
      label = 'TEST BOSS';
      subBadge = '4 BOSS';
      accent = GameConstants.hudGoldColor;
      borderColor = GameConstants.pixelDangerRed;
      bgColor = GameConstants.hudBossPanelBgColor;
    } else if (target.hero != null) {
      icon = Icons.swap_horiz_rounded;
      label = 'ĐỔI NV';
      subBadge = _shortClassTag(target.hero!.type);
      accent = target.hero!.themeColor;
      borderColor = target.hero!.themeColor;
      bgColor = GameConstants.pixelPanelDark;
    } else {
      icon = Icons.bolt_rounded;
      label = 'LƯỚT';
      subBadge = 'NHANH';
      accent = GameConstants.hudTextPrimaryColor;
      borderColor = GameConstants.cardBorderColor;
      bgColor = GameConstants.hudSurfaceColor;
    }

    return Semantics(
      button: true,
      label: label,
      child: GestureDetector(
        key: const Key('lobby_interact_button'),
        onTapDown: (_) => setState(() => _isPressed = true),
        onTapUp: (_) => setState(() => _isPressed = false),
        onTapCancel: () => setState(() => _isPressed = false),
        onTap: widget.onPressed,
        child: AnimatedScale(
          scale: _isPressed ? 0.92 : 1.0,
          duration: const Duration(milliseconds: 75),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            width: buttonSize,
            height: buttonSize,
            padding: const EdgeInsets.all(4),
            decoration: GameConstants.hudPixelBoxDecoration(
              color: bgColor,
              borderColor: borderColor,
              borderWidth: target.hasTarget
                  ? 2.5
                  : GameConstants.hudBorderWidth,
              borderRadius: GameConstants.hudModalCornerRadius,
            ),
            child: Container(
              // Viền trong mảnh tạo cảm giác nút nổi kiểu game pixel cổ điển
              padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 2),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(
                  GameConstants.hudCornerRadius - 1,
                ),
                border: Border.all(
                  color: accent.withValues(
                    alpha: target.hasTarget ? 0.45 : 0.20,
                  ),
                  width: 1,
                ),
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      icon,
                      color: accent,
                      size: widget.isCompact ? 24.0 : 28.0,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GameConstants.hudTextStyle(
                        fontSize: widget.isCompact
                            ? 9.5
                            : GameConstants.hudStatFontSize,
                        color: target.hasTarget
                            ? accent
                            : GameConstants.hudTextPrimaryColor,
                        fontWeight: FontWeight.w900,
                        height: 1.1,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 1.5,
                      ),
                      decoration: BoxDecoration(
                        color: GameConstants.pixelInk.withValues(alpha: 0.85),
                        borderRadius: BorderRadius.circular(
                          GameConstants.hudBarCornerRadius,
                        ),
                      ),
                      child: Text(
                        subBadge,
                        style: GameConstants.hudTextStyle(
                          fontSize: 8.0,
                          color: target.hasTarget
                              ? GameConstants.hudGoldColor
                              : GameConstants.hudTextSecondaryColor,
                          fontWeight: FontWeight.w800,
                          height: 1.1,
                          tabularNumbers: true,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// [TẠM THỜI] Khu vực test Boss nhanh: hộp thoại chọn thẳng 1 trong 4 Boss (1-1..1-4) không cần mở khóa
class _QuickBossTestDialog extends StatelessWidget {
  const _QuickBossTestDialog();

  static Future<StageInfo?> show(BuildContext context) {
    return showDialog<StageInfo>(
      context: context,
      builder: (_) => const _QuickBossTestDialog(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final stages = StageInfo.availableStages;

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 620, maxHeight: 330),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: GameConstants.hudPixelBoxDecoration(
            color: GameConstants.pixelInk,
            borderColor: GameConstants.pixelDangerRed,
            borderRadius: GameConstants.hudModalCornerRadius,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Tiêu đề hộp thoại Test Boss
              Row(
                children: [
                  const Icon(
                    Icons.whatshot_rounded,
                    color: GameConstants.hudGoldColor,
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '[TẠM] CHỌN NHANH 4 BOSS ĐỂ TEST',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GameConstants.hudTextStyle(
                        fontSize: 13.5,
                        color: GameConstants.hudGoldColor,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                  SizedBox(
                    width: GameConstants.hudMinTouchTarget,
                    height: GameConstants.hudMinTouchTarget,
                    child: IconButton(
                      key: const Key('close_boss_test_dialog_button'),
                      tooltip: 'Đóng',
                      onPressed: () {
                        AudioSettingsService.instance.playUiClick();
                        Navigator.of(context).pop(null);
                      },
                      icon: const Icon(
                        Icons.close_rounded,
                        color: GameConstants.hudTextPrimaryColor,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),

              // Lưới 2x2 hiển thị đủ 4 Boss (mở khóa sẵn để test trực tiếp)
              Expanded(
                child: Column(
                  children: [
                    Expanded(
                      child: Row(
                        children: [
                          Expanded(child: _buildBossCard(context, stages[0])),
                          const SizedBox(width: 8),
                          Expanded(child: _buildBossCard(context, stages[1])),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    Expanded(
                      child: Row(
                        children: [
                          Expanded(child: _buildBossCard(context, stages[2])),
                          const SizedBox(width: 8),
                          Expanded(child: _buildBossCard(context, stages[3])),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBossCard(BuildContext context, StageInfo stage) {
    return Container(
      decoration: GameConstants.hudPixelBoxDecoration(
        color: GameConstants.pixelPanelDark,
        borderColor: stage.themeColor,
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          key: Key('quick_boss_stage_${stage.stageCode}'),
          borderRadius: BorderRadius.circular(GameConstants.hudCornerRadius),
          onTap: () {
            AudioSettingsService.instance.playUiClick();
            Navigator.of(context).pop(stage);
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            child: Row(
              children: [
                // Ảnh pixel của Boss
                Container(
                  width: 48,
                  height: 48,
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: GameConstants.pixelInk,
                    borderRadius: BorderRadius.circular(
                      GameConstants.hudBarCornerRadius,
                    ),
                    border: Border.all(
                      color: stage.themeColor.withValues(alpha: 0.75),
                      width: 1.5,
                    ),
                  ),
                  child: Image.asset(
                    stage.bossAssetPath,
                    fit: BoxFit.contain,
                    filterQuality: FilterQuality.none,
                  ),
                ),
                const SizedBox(width: 10),
                // Thông tin Màn & Boss
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 5,
                              vertical: 1.5,
                            ),
                            decoration: BoxDecoration(
                              color: stage.themeColor,
                              borderRadius: BorderRadius.circular(
                                GameConstants.hudBarCornerRadius,
                              ),
                            ),
                            child: Text(
                              stage.stageCode,
                              style: GameConstants.hudTextStyle(
                                fontSize: 9.5,
                                color: GameConstants.pixelInk,
                                fontWeight: FontWeight.w900,
                                tabularNumbers: true,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              'HP ${stage.bossMaxHp.toInt()}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: GameConstants.hudTextStyle(
                                fontSize: 9.5,
                                color: GameConstants.pixelDangerRed,
                                fontWeight: FontWeight.w800,
                                tabularNumbers: true,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        stage.bossName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GameConstants.hudTextStyle(
                          fontSize: 11.0,
                          color: GameConstants.hudTextPrimaryColor,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      Text(
                        stage.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GameConstants.hudTextStyle(
                          fontSize: 9.0,
                          color: GameConstants.hudTextSecondaryColor,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
                const Icon(
                  Icons.play_arrow_rounded,
                  color: GameConstants.hudGoldColor,
                  size: 22,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
